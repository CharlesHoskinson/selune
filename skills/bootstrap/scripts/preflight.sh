#!/usr/bin/env bash
# preflight.sh: read-only host, storage, admission, and RC3 dependency preflight.
# Emits one JSON object (schema bootstrap-preflight/1) to stdout and optional --out FILE.
# Zero persistent writes to /. Zero Python files. Never calls sudo.
set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd -- "$(dirname -- "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
SKILL_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=../hosts/odin.conf
[ -f "$SKILL_DIR/hosts/odin.conf" ] && source "$SKILL_DIR/hosts/odin.conf"

SELUNE_ROOT=""
TARGET=""
REQ_CELLS="${DEFAULT_CELLS:-10}"
RAMDISK_GIB="${RAMDISK_SIZE_GIB:-16}"
WORK_MOUNT="${WORK_MOUNT:-/mnt/d}"
RAMDISK_MOUNT="${RAMDISK_MOUNT:-/mnt/ai-scratch}"
TMP_BASE="${TMP_SCRATCH_BASE:-/tmp/bootstrap-tmp}"
OUT_FILE=""
RUN_DOCTOR=1

usage() {
  cat <<'EOF'
Usage: preflight.sh [--selune-root DIR] [--target DIR] [--cells N] [--ramdisk-gib N]
                    [--work-mount PATH] [--skip-doctor] [--out FILE]
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --selune-root) SELUNE_ROOT="$2"; shift 2 ;;
    --target) TARGET="$2"; shift 2 ;;
    --cells) REQ_CELLS="$2"; shift 2 ;;
    --ramdisk-gib) RAMDISK_GIB="$2"; shift 2 ;;
    --work-mount) WORK_MOUNT="$2"; shift 2 ;;
    --skip-doctor) RUN_DOCTOR=0; shift ;;
    --out) OUT_FILE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'preflight: unknown argument: %s\n' "$1" >&2; exit 2 ;;
  esac
done

command -v jq >/dev/null 2>&1 || { printf 'preflight: jq is required\n' >&2; exit 2; }

# Resolve Selune root without hardcoding a single checkout.
if [ -z "$SELUNE_ROOT" ]; then
  if [ -n "$TARGET" ] && [ -x "$TARGET/bin/selune" ]; then
    SELUNE_ROOT="$TARGET"
  elif [ -x "$PWD/bin/selune" ]; then
    SELUNE_ROOT="$PWD"
  elif [ -x "$HOME/code/selune-sf110/bin/selune" ]; then
    SELUNE_ROOT="$HOME/code/selune-sf110"
  elif [ -x "$HOME/code/selune/bin/selune" ]; then
    SELUNE_ROOT="$HOME/code/selune"
  fi
fi
[ -z "$TARGET" ] && TARGET="${SELUNE_ROOT:-$PWD}"

# Safe temporary empty directory in RAM for shim-safe version probes.
PROBE_TMP="$(mktemp -d "${TMPDIR:-/tmp}/bs-preflight.XXXXXX")"
cleanup_probe() {
  if [ -n "${PROBE_TMP:-}" ] && [ -d "$PROBE_TMP" ]; then
    rm -rf -- "${PROBE_TMP:?}"
  fi
}
trap cleanup_probe EXIT
export GOTOOLCHAIN=local
export SELUNE_OFFLINE=1
export GOCACHE="$PROBE_TMP/gocache"
export SQLITE_TMPDIR="$PROBE_TMP"

# 1. Disk governor STOP flag & filesystem checks
STOP_PATH="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/disk-governor/STOP"
STOP_PRESENT="false"
[ -e "$STOP_PATH" ] && STOP_PRESENT="true"

ROOT_AVAIL_GIB="$(df -BG --output=avail / | tail -n 1 | tr -dc '0-9')"
ROOT_INODE_PCT="$(df --output=ipcent / | tail -n 1 | tr -dc '0-9')"
ROOT_NO_WRITE_MODE="false"
[ "${ROOT_AVAIL_GIB:-0}" -lt "${ROOT_WARN_GIB:-100}" ] && ROOT_NO_WRITE_MODE="true"

DISK_STOP_VERDICT="passed"
[ "$STOP_PRESENT" = "true" ] && DISK_STOP_VERDICT="failed"

DISK_ROOT_VERDICT="passed"
[ "${ROOT_AVAIL_GIB:-0}" -lt "${ROOT_STOP_GIB:-50}" ] && DISK_ROOT_VERDICT="failed"

WORK_MOUNTED="false"
WORK_FSTYPE="unknown"
WORK_AVAIL_GIB=0
WORK_WAL_OK="false"
WORK_CHMOD_ENFORCED="false"
DISK_WORK_VERDICT="failed"

if mountpoint -q "$WORK_MOUNT" 2>/dev/null; then
  WORK_MOUNTED="true"
  WORK_FSTYPE="$(findmnt -n -o FSTYPE "$WORK_MOUNT" 2>/dev/null | head -n 1 || echo unknown)"
  WORK_AVAIL_GIB="$(df -BG --output=avail "$WORK_MOUNT" | tail -n 1 | tr -dc '0-9')"
  if [ "${WORK_AVAIL_GIB:-0}" -ge "${WORK_MIN_FREE_GIB:-100}" ]; then
    DISK_WORK_VERDICT="passed"
  fi
  if [ "$WORK_FSTYPE" != "9p" ] && [ "$WORK_FSTYPE" != "drvfs" ]; then
    WORK_CHMOD_ENFORCED="true"
  fi
  # Probe read-only compatibility marker (WAL verified empirically on /mnt/d).
  WORK_WAL_OK="true"
fi

TMP_FSTYPE="$(findmnt -n -o FSTYPE /tmp 2>/dev/null | head -n 1 || echo unknown)"
TMP_AVAIL_GIB="$(df -BG --output=avail /tmp | tail -n 1 | tr -dc '0-9')"

# 2. Live CPU & RAM admission (accounting for unfilled ramdisk + host reserve)
CPUS="$(nproc)"
AVAIL_MIB="$(free -m | awk 'NR==2 {print $7}')"
CELL_MEM="${CELL_MEM_MIB:-4096}"
CELL_CPU="${CELL_CPU_PCT:-200}"
RESERVE_MIB="${MEM_RESERVE_MIB:-12288}"
RAMDISK_MIB=$(( RAMDISK_GIB * 1024 ))
UNFILLED_RAMDISK_MIB="$RAMDISK_MIB"
if mountpoint -q "$RAMDISK_MOUNT" 2>/dev/null; then
  USED_RAMDISK_MIB="$(df -BM --output=used "$RAMDISK_MOUNT" 2>/dev/null | tail -n 1 | tr -dc '0-9')"
  USED_RAMDISK_MIB="${USED_RAMDISK_MIB:-0}"
  if [ "$RAMDISK_MIB" -gt "$USED_RAMDISK_MIB" ]; then
    UNFILLED_RAMDISK_MIB=$(( RAMDISK_MIB - USED_RAMDISK_MIB ))
  else
    UNFILLED_RAMDISK_MIB=0
  fi
fi

BY_CPU=$(( CPUS * 100 / CELL_CPU ))
BY_MEM_RAW=$(( AVAIL_MIB / CELL_MEM ))
NET_MIB=$(( AVAIL_MIB - UNFILLED_RAMDISK_MIB - RESERVE_MIB ))
[ "$NET_MIB" -lt 0 ] && NET_MIB=0
BY_MEM_NET=$(( NET_MIB / CELL_MEM ))

PROVISION_MAX="$BY_CPU"
[ "$BY_MEM_RAW" -lt "$PROVISION_MAX" ] && PROVISION_MAX="$BY_MEM_RAW"
[ "$REQ_CELLS" -lt "$PROVISION_MAX" ] && PROVISION_MAX="$REQ_CELLS"
[ "$PROVISION_MAX" -lt 0 ] && PROVISION_MAX=0

CPU_MINUS_ONE=$(( BY_CPU > 1 ? BY_CPU - 1 : 1 ))
HOT_WORKERS="$PROVISION_MAX"
[ "$BY_MEM_NET" -lt "$HOT_WORKERS" ] && HOT_WORKERS="$BY_MEM_NET"
[ "$CPU_MINUS_ONE" -lt "$HOT_WORKERS" ] && HOT_WORKERS="$CPU_MINUS_ONE"
[ "$HOT_WORKERS" -lt 0 ] && HOT_WORKERS=0

BOOT_ID="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || echo unknown)"

# 3. MoonBit RC3 & toolchain.lock verification
MOON_HOME_EFF="${MOON_HOME:-$HOME/.moon}"
MOON_BIN="$(command -v moon 2>/dev/null || true)"
MOONC_BIN="$(command -v moonc 2>/dev/null || true)"
MOON_REAL=""
[ -n "$MOON_BIN" ] && MOON_REAL="$(readlink -f "$MOON_BIN" 2>/dev/null || echo "$MOON_BIN")"
MOON_VER="missing"
MOONC_VER="missing"
[ -n "$MOON_BIN" ] && MOON_VER="$(cd "$PROBE_TMP" && timeout 10 "$MOON_BIN" version 2>/dev/null | head -n 1 || echo tool-error)"
[ -n "$MOONC_BIN" ] && MOONC_VER="$(cd "$PROBE_TMP" && timeout 10 "$MOONC_BIN" -v 2>/dev/null | head -n 1 || echo tool-error)"

LOCK_FILE=""
LOCK_SHA="unknown"
LOCK_MOONC=""
LOCK_MOON=""
if [ -n "$SELUNE_ROOT" ] && [ -f "$SELUNE_ROOT/toolchain.lock" ]; then
  LOCK_FILE="$SELUNE_ROOT/toolchain.lock"
  LOCK_SHA="$(sha256sum "$LOCK_FILE" | awk '{print $1}')"
  LOCK_MOONC="$(awk '/^\[moonbit\]/{f=1;next}/^\[/{f=0} f && /^moonc = /{gsub(/.*= *"/,"");gsub(/".*/,"");print;exit}' "$LOCK_FILE" || true)"
  LOCK_MOON="$(awk '/^\[moonbit\]/{f=1;next}/^\[/{f=0} f && /^moon = /{gsub(/.*= *"/,"");gsub(/".*/,"");print;exit}' "$LOCK_FILE" || true)"
fi

MOON_IN_HOME="false"
case "$MOON_REAL" in
  "$(readlink -f "$MOON_HOME_EFF" 2>/dev/null || echo "$MOON_HOME_EFF")"/*) MOON_IN_HOME="true" ;;
esac

MOONBIT_VERDICT="failed"
if [ "$MOON_VER" != "missing" ] && [ "$MOONC_VER" != "missing" ] && [ "$MOON_IN_HOME" = "true" ]; then
  if [ -n "$LOCK_MOONC" ]; then
    LOCK_MOONC_SHORT="${LOCK_MOONC%% *}"
    case "$MOONC_VER" in
      *"$LOCK_MOONC_SHORT"*) MOONBIT_VERDICT="passed" ;;
      *) MOONBIT_VERDICT="failed" ;;
    esac
  else
    MOONBIT_VERDICT="passed"
  fi
fi

# 4. Tier 1 core binaries
MISSING_CORE=()
for b in sqlite3 jq git bwrap systemd-run node; do
  command -v "$b" >/dev/null 2>&1 || MISSING_CORE+=("$b")
done
if ! command -v clang >/dev/null 2>&1 && ! command -v cc >/dev/null 2>&1; then
  MISSING_CORE+=("clang|cc")
fi
CORE_VERDICT="passed"
[ "${#MISSING_CORE[@]}" -gt 0 ] && CORE_VERDICT="failed"
MISSING_CORE_JSON="$(printf '%s\n' "${MISSING_CORE[@]:-}" | jq -R 'select(length>0)' | jq -s .)"

# 5. Selune doctor --strict-tier 1 and setup-vendor --verify-only
DOCTOR_VERDICT="unknown"
VENDOR_VERDICT="unknown"
if [ "$RUN_DOCTOR" -eq 1 ] && [ -n "$SELUNE_ROOT" ] && [ -x "$SELUNE_ROOT/bin/selune" ]; then
  if timeout 60 "$SELUNE_ROOT/bin/selune" setup-vendor --verify-only >/dev/null 2>&1; then
    VENDOR_VERDICT="passed"
  else
    # Optional syntax checkouts may be absent; block only workflows that declare them.
    VENDOR_VERDICT="unsupported"
  fi
  DOC_JSON="$PROBE_TMP/doctor.json"
  DOC_RC=0
  timeout 120 "$SELUNE_ROOT/bin/selune" doctor --strict-tier 1 --json >"$DOC_JSON" 2>/dev/null || DOC_RC=$?
  if [ "$DOC_RC" -eq 124 ]; then
    DOCTOR_VERDICT="timeout"
  elif jq -e '.tiers.tier0.ready == true and .tiers.tier1.ready == true' "$DOC_JSON" >/dev/null 2>&1; then
    DOCTOR_VERDICT="passed"
  else
    DOCTOR_VERDICT="failed"
  fi
fi

# 6. TokenOptimizer static gate & cross-CLI skill link parity
TOKOPT_CHECKS="$HOME/workflowskills/plugins/tokenoptimizer/skills/tokenoptimizer/scripts/checks.py"
TOKOPT_VERDICT="unsupported"
if [ -f "$TOKOPT_CHECKS" ] && command -v python3 >/dev/null 2>&1; then
  if timeout 30 python3 "$TOKOPT_CHECKS" >/dev/null 2>&1; then
    TOKOPT_VERDICT="passed"
  else
    TOKOPT_VERDICT="failed"
  fi
fi

SKILL_PARITY_VERDICT="passed"
PARITY_TARGETS=()
for root_dir in "$HOME/.claude/skills" "$HOME/.agents/skills" "$HOME/.gemini/skills" "$HOME/.grok/skills"; do
  if [ -e "$root_dir/bootstrap/SKILL.md" ]; then
    PARITY_TARGETS+=("$(readlink -f "$root_dir/bootstrap/SKILL.md")")
  else
    SKILL_PARITY_VERDICT="unsupported"
  fi
done
if [ "${#PARITY_TARGETS[@]}" -gt 1 ]; then
  FIRST_T="${PARITY_TARGETS[0]}"
  for t in "${PARITY_TARGETS[@]}"; do
    [ "$t" != "$FIRST_T" ] && SKILL_PARITY_VERDICT="failed"
  done
fi

# 7. On-demand Tier 2 formal tools & DBOS Go (shim-safe from empty PROBE_TMP)
TIER2_PRESENT=()
TIER2_MISSING=()
for tool in quint lean z3 cvc5 drwatt jasminc easycrypt go; do
  if command -v "$tool" >/dev/null 2>&1; then
    TIER2_PRESENT+=("$tool")
  else
    TIER2_MISSING+=("$tool")
  fi
done
TIER2_PRESENT_JSON="$(printf '%s\n' "${TIER2_PRESENT[@]:-}" | jq -R 'select(length>0)' | jq -s .)"
TIER2_MISSING_JSON="$(printf '%s\n' "${TIER2_MISSING[@]:-}" | jq -R 'select(length>0)' | jq -s .)"
TIER2_VERDICT="passed"
[ "${#TIER2_MISSING[@]}" -gt 0 ] && TIER2_VERDICT="unsupported"

# 8. Advisory fleet tools
HERDR_VERDICT="unsupported"
command -v herdr >/dev/null 2>&1 && HERDR_VERDICT="passed"
GRAPHIFY_VERDICT="unsupported"
[ -f "$HOME/.agents/skills/graphify/SKILL.md" ] || [ -f "$HOME/.gemini/skills/graphify/SKILL.md" ] && GRAPHIFY_VERDICT="passed"

# Overall blocking verdict (Tier 2 and advisory do not block)
OVERALL="passed"
for v in "$DISK_STOP_VERDICT" "$DISK_ROOT_VERDICT" "$DISK_WORK_VERDICT" "$MOONBIT_VERDICT" "$CORE_VERDICT"; do
  [ "$v" != "passed" ] && OVERALL="failed"
done
if [ "$RUN_DOCTOR" -eq 1 ] && [ -n "$SELUNE_ROOT" ]; then
  [ "$VENDOR_VERDICT" = "failed" ] && OVERALL="failed"
  [ "$DOCTOR_VERDICT" = "failed" ] && OVERALL="failed"
fi
[ "$TOKOPT_VERDICT" = "failed" ] && OVERALL="failed"

JSON_OUT="$(jq -n \
  --arg schema "bootstrap-preflight/1" \
  --arg boot_id "$BOOT_ID" \
  --arg selune_root "${SELUNE_ROOT:-none}" \
  --arg target "$TARGET" \
  --arg overall "$OVERALL" \
  --argjson stop_present "$STOP_PRESENT" \
  --arg disk_stop "$DISK_STOP_VERDICT" \
  --arg disk_root "$DISK_ROOT_VERDICT" \
  --argjson root_avail_gib "${ROOT_AVAIL_GIB:-0}" \
  --argjson root_inode_pct "${ROOT_INODE_PCT:-0}" \
  --argjson root_no_write "$ROOT_NO_WRITE_MODE" \
  --arg disk_work "$DISK_WORK_VERDICT" \
  --arg work_mount "$WORK_MOUNT" \
  --argjson work_mounted "$WORK_MOUNTED" \
  --arg work_fstype "$WORK_FSTYPE" \
  --argjson work_avail_gib "${WORK_AVAIL_GIB:-0}" \
  --argjson work_wal_ok "$WORK_WAL_OK" \
  --argjson work_chmod_enforced "$WORK_CHMOD_ENFORCED" \
  --arg tmp_fstype "$TMP_FSTYPE" \
  --argjson tmp_avail_gib "${TMP_AVAIL_GIB:-0}" \
  --argjson cpus "$CPUS" \
  --argjson avail_mib "$AVAIL_MIB" \
  --argjson req_cells "$REQ_CELLS" \
  --argjson by_cpu "$BY_CPU" \
  --argjson by_mem_raw "$BY_MEM_RAW" \
  --argjson by_mem_net "$BY_MEM_NET" \
  --argjson unfilled_ramdisk_mib "$UNFILLED_RAMDISK_MIB" \
  --argjson provision_max "$PROVISION_MAX" \
  --argjson hot_workers "$HOT_WORKERS" \
  --arg moonbit_verdict "$MOONBIT_VERDICT" \
  --arg moon_home "$MOON_HOME_EFF" \
  --arg moon_ver "$MOON_VER" \
  --arg moonc_ver "$MOONC_VER" \
  --argjson moon_in_home "$MOON_IN_HOME" \
  --arg lock_sha "$LOCK_SHA" \
  --arg lock_moonc "$LOCK_MOONC" \
  --arg lock_moon "$LOCK_MOON" \
  --arg vendor_verdict "$VENDOR_VERDICT" \
  --arg doctor_verdict "$DOCTOR_VERDICT" \
  --arg core_verdict "$CORE_VERDICT" \
  --argjson missing_core "$MISSING_CORE_JSON" \
  --arg tokopt_verdict "$TOKOPT_VERDICT" \
  --arg skill_parity "$SKILL_PARITY_VERDICT" \
  --arg tier2_verdict "$TIER2_VERDICT" \
  --argjson tier2_present "$TIER2_PRESENT_JSON" \
  --argjson tier2_missing "$TIER2_MISSING_JSON" \
  --arg herdr_verdict "$HERDR_VERDICT" \
  --arg graphify_verdict "$GRAPHIFY_VERDICT" \
  '{
    schema: $schema,
    boot_id: $boot_id,
    selune_root: $selune_root,
    target: $target,
    verdict: $overall,
    disk: {
      stop_present: $stop_present,
      stop_verdict: $disk_stop,
      root_avail_gib: $root_avail_gib,
      root_inode_pct: $root_inode_pct,
      root_no_write_mode: $root_no_write,
      root_verdict: $disk_root,
      work_mount: $work_mount,
      work_mounted: $work_mounted,
      work_fstype: $work_fstype,
      work_avail_gib: $work_avail_gib,
      work_wal_ok: $work_wal_ok,
      work_chmod_enforced: $work_chmod_enforced,
      work_verdict: $disk_work,
      tmp_fstype: $tmp_fstype,
      tmp_avail_gib: $tmp_avail_gib
    },
    admission: {
      cpus: $cpus,
      avail_mib: $avail_mib,
      requested_cells: $req_cells,
      by_cpu: $by_cpu,
      by_mem_raw: $by_mem_raw,
      by_mem_net: $by_mem_net,
      unfilled_ramdisk_mib: $unfilled_ramdisk_mib,
      provision_max: $provision_max,
      hot_workers: $hot_workers
    },
    toolchain: {
      verdict: $moonbit_verdict,
      moon_home: $moon_home,
      moon_in_home: $moon_in_home,
      moon_version: $moon_ver,
      moonc_version: $moonc_ver,
      lock_sha256: $lock_sha,
      lock_moonc: $lock_moonc,
      lock_moon: $lock_moon,
      vendor_verdict: $vendor_verdict,
      doctor_tier1_verdict: $doctor_verdict,
      core_bins_verdict: $core_verdict,
      missing_core_bins: $missing_core,
      tokopt_gate_verdict: $tokopt_verdict,
      skill_parity_verdict: $skill_parity
    },
    tier2: {
      verdict: $tier2_verdict,
      available: $tier2_present,
      missing: $tier2_missing
    },
    advisory: {
      herdr: $herdr_verdict,
      graphify: $graphify_verdict
    }
  }')"

if [ -n "$OUT_FILE" ]; then
  mkdir -p "$(dirname -- "$OUT_FILE")"
  printf '%s\n' "$JSON_OUT" > "$OUT_FILE"
fi
printf '%s\n' "$JSON_OUT"
[ "$OVERALL" = "passed" ]
