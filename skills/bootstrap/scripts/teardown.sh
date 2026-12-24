#!/usr/bin/env bash
# teardown.sh: journal-verified safe teardown for one bootstrap run.
# Defaults to --dry-run. Pass --apply to execute. Never touches DBs, services, or mounts.
set -euo pipefail
export LC_ALL=C

RUN_DIR=""
APPLY=0

usage() {
  cat <<'EOF'
Usage: teardown.sh --run DIR [--dry-run | --apply]
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --run) RUN_DIR="$2"; shift 2 ;;
    --dry-run) APPLY=0; shift ;;
    --apply) APPLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'teardown: unknown argument: %s\n' "$1" >&2; exit 2 ;;
  esac
done

[ -n "$RUN_DIR" ] || { printf 'teardown: --run DIR is required\n' >&2; exit 2; }
if [ ! -e "$RUN_DIR" ]; then
  printf 'teardown: run directory already absent (idempotent exit 0): %s\n' "$RUN_DIR"
  exit 0
fi
[ ! -L "$RUN_DIR" ] || { printf 'teardown: refusing symlink run dir: %s\n' "$RUN_DIR" >&2; exit 1; }

RUN_REAL="$(readlink -f "$RUN_DIR")"
STATE_FILE="$RUN_REAL/bootstrap-state.json"
[ -f "$STATE_FILE" ] || { printf 'teardown: missing journal %s; refusing blind delete\n' "$STATE_FILE" >&2; exit 1; }

SELUNE_ROOT="$(jq -r '.selune_root // empty' "$STATE_FILE")"
CELLS_ROOT="$(jq -r '.cells_root // empty' "$STATE_FILE")"
SCRATCH_DIR="$(jq -r '.scratch_dir // empty' "$STATE_FILE")"
MOUNT_PATH="$(jq -r '.ramdisk_mount // "/mnt/ai-scratch"' "$STATE_FILE")"
RECORDED_RUN="$(jq -r '.run_dir // empty' "$STATE_FILE")"

[ "$(readlink -f "$RECORDED_RUN")" = "$RUN_REAL" ] || {
  printf 'teardown: journal run_dir (%s) does not match target (%s)\n' "$RECORDED_RUN" "$RUN_REAL" >&2
  exit 1
}

# Always refuse teardown when any cell has dirty or unlanded work (no force bypass).
DIRTY_CELLS=()
if [ -d "$CELLS_ROOT/cells" ]; then
  for wt in "$CELLS_ROOT/cells"/*; do
    [ -d "$wt/.git" ] || [ -f "$wt/.git" ] || continue
    if [ -n "$(git --no-optional-locks -C "$wt" status --porcelain 2>/dev/null || true)" ]; then
      DIRTY_CELLS+=("$wt")
    fi
  done
fi
if [ "${#DIRTY_CELLS[@]}" -gt 0 ]; then
  printf 'teardown: refusing teardown with dirty or unlanded cells:\n' >&2
  printf '  %s\n' "${DIRTY_CELLS[@]}" >&2
  exit 1
fi

if [ "$APPLY" -eq 0 ]; then
  printf 'TEARDOWN DRY-RUN for %s\n' "$RUN_REAL"
  [ -f "$RUN_REAL/warden/timer-unit.txt" ] && printf '  would stop timer: %s\n' "$(cat "$RUN_REAL/warden/timer-unit.txt")"
  [ -n "$CELLS_ROOT" ] && printf '  would abandon/reclaim cells under: %s\n' "$CELLS_ROOT"
  [ -n "$SCRATCH_DIR" ] && printf '  would remove scratch dir: %s\n' "$SCRATCH_DIR"
  printf '  would remove run dir: %s\n' "$RUN_REAL"
  printf '  databases, DBOS service, and host mounts: untouched\n'
  exit 0
fi

# 1. Stop recorded Warden timer if present.
if [ -f "$RUN_REAL/warden/timer-unit.txt" ]; then
  WARDEN_TIMER="$(cat "$RUN_REAL/warden/timer-unit.txt")"
  systemctl --user stop "${WARDEN_TIMER}.timer" "${WARDEN_TIMER}.service" 2>/dev/null || true
fi

# 2. Abandon/reclaim all cells recorded under CELLS_ROOT.
if [ -n "$SELUNE_ROOT" ] && [ -x "$SELUNE_ROOT/bin/selune" ] && [ -d "$CELLS_ROOT" ]; then
  SELUNE_BIN="$SELUNE_ROOT/bin/selune"
  for id in $("$SELUNE_BIN" cells --root "$CELLS_ROOT" list 2>/dev/null | jq -r '.[] | select(.state=="created" or .state=="running") | .cell' || true); do
    "$SELUNE_BIN" cells --root "$CELLS_ROOT" abandon --cell "$id" || true
    "$SELUNE_BIN" cells --root "$CELLS_ROOT" reclaim --cell "$id" || true
  done
  for id in $("$SELUNE_BIN" cells --root "$CELLS_ROOT" list 2>/dev/null | jq -r '.[] | select(.state=="submitted") | .cell' || true); do
    "$SELUNE_BIN" cells --root "$CELLS_ROOT" reclaim --cell "$id" || true
  done
  "$SELUNE_BIN" cells --root "$CELLS_ROOT" reconcile || true
  "$SELUNE_BIN" cells --root "$CELLS_ROOT" metrics || true
fi

# 3. Stop any stray user units referencing CELLS_ROOT.
if [ -n "$CELLS_ROOT" ]; then
  while read -r u; do
    [ -n "$u" ] && systemctl --user stop "$u" 2>/dev/null || true
  done < <(systemctl --user list-units --all --no-pager 2>/dev/null | { grep -F "$CELLS_ROOT" || true; } | awk '{print $1}')
fi

# 4. Print plan-only Dreamscape teardown note if mounted (never calls sudo/umount).
if mountpoint -q "$MOUNT_PATH" 2>/dev/null; then
  printf 'teardown: mount still present at %s (owner-only: flush/checkpoint first, then umount)\n' "$MOUNT_PATH"
fi

# 5. Remove verified per-run RAM scratch dir (check ownership, non-symlink).
if [ -n "$SCRATCH_DIR" ] && [ -d "$SCRATCH_DIR" ] && [ ! -L "$SCRATCH_DIR" ]; then
  if [ "$(stat -c %u "$SCRATCH_DIR")" = "$(id -u)" ]; then
    SCRATCH_SIZE="$(du -sh "$SCRATCH_DIR" 2>/dev/null | awk '{print $1}')"
    rm -rf -- "${SCRATCH_DIR:?}"
    printf 'teardown: removed scratch %s (freed %s)\n' "$SCRATCH_DIR" "${SCRATCH_SIZE:-unknown}"
  fi
fi

# 6. Remove verified run directory and report space freed.
RUN_SIZE="$(du -sh "$RUN_REAL" 2>/dev/null | awk '{print $1}')"
rm -rf -- "${RUN_REAL:?}"
printf 'teardown: removed run %s (freed %s)\n' "$RUN_REAL" "${RUN_SIZE:-unknown}"
