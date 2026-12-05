#!/usr/bin/env bash
# Selûne Selective `.mbti` Interface Refresher (Zero Python, matches Warden WD-MBTI-001)
# Finds MoonBit packages whose `pkg.generated.mbti` is older than non-test `.mbt`
# sources (mtime > mbti_mtime + grace) and runs `moon info` ONLY on those stale packages.
set -euo pipefail

resolve_script_dir() {
  local src="${BASH_SOURCE[0]}"
  while [ -L "$src" ]; do
    local dir
    dir="$(cd -P "$(dirname "$src")" && pwd)"
    src="$(readlink "$src")"
    [[ "$src" != /* ]] && src="$dir/$src"
  done
  cd -P "$(dirname "$src")" && pwd
}

SCRIPT_DIR="$(resolve_script_dir)"
REPO_ROOT="$(cd -P "$SCRIPT_DIR/.." && pwd)"

for _p in \
  "${MOON_HOME:-$HOME/.moon}/bin" \
  "$HOME/.local/bin"; do
  if [ -d "$_p" ] && [[ ":$PATH:" != *":$_p:"* ]]; then
    PATH="$_p:$PATH"
  fi
done
export PATH
export LC_ALL="${LC_ALL:-C}"
export TZ="${TZ:-UTC}"

die() {
  echo "[mbti-refresh] ERROR: $*" >&2
  exit 1
}

info() {
  echo "[mbti-refresh] $*"
}

run_scoped() {
  local mem_max="${SELUNE_MEMORY_MAX:-8G}"
  local swap_max="${SELUNE_SWAP_MAX:-2G}"
  if [ "${SELUNE_NO_SCOPE:-0}" != "1" ] \
    && [ "$(uname -s)" = "Linux" ] \
    && command -v systemd-run >/dev/null 2>&1 \
    && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    systemd-run --user --scope --quiet \
      -p "MemoryMax=${mem_max}" \
      -p "MemorySwapMax=${swap_max}" \
      -- "$@"
  else
    "$@"
  fi
}

file_mtime() {
  local p="$1"
  if stat -c %Y "$p" >/dev/null 2>&1; then
    stat -c %Y "$p"
  elif stat -f %m "$p" >/dev/null 2>&1; then
    stat -f %m "$p"
  else
    die "Neither GNU stat (-c %Y) nor BSD stat (-f %m) is available."
  fi
}

usage() {
  cat <<'EOF'
Usage: selune mbti-refresh [OPTIONS] [path...]

Finds packages whose `pkg.generated.mbti` is older than any non-test `.mbt`
source in the same directory (excluding `*_test.mbt` and `*_wbtest.mbt`, using
the same 2-second grace window as Warden WD-MBTI-001) and runs `moon info`
ONLY on those stale packages, grouped by enclosing `moon.mod`.

Options:
  --dry-run, -n     List stale packages and planned `moon info` commands; modify nothing (exit 0)
  --check           Check freshness without modifying files; exit 1 if any package is stale
  --libs-only       Scan only under libs/ (matches Warden default WD-MBTI-001 scope)
  --grace <SEC>     Mtime grace window in seconds (default: 2)
  -h, --help        Show this help message

Arguments:
  [path...]         Optional directories to scan (default: entire repository,
                    excluding .git, _build, .mooncakes, .lake, target, tools/vendor, node_modules)
EOF
}

DRY_RUN=0
CHECK_ONLY=0
LIBS_ONLY=0
GRACE_SEC=2
SCAN_ARGS=()

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help|help)
      usage
      exit 0
      ;;
    --dry-run|-n)
      DRY_RUN=1
      shift
      ;;
    --check)
      CHECK_ONLY=1
      shift
      ;;
    --libs-only)
      LIBS_ONLY=1
      shift
      ;;
    --grace)
      [ $# -ge 2 ] || die "--grace requires a non-negative integer"
      GRACE_SEC="$2"
      shift 2
      ;;
    --grace=*)
      GRACE_SEC="${1#--grace=}"
      shift
      ;;
    --)
      shift
      while [ $# -gt 0 ]; do
        SCAN_ARGS+=("$1")
        shift
      done
      ;;
    -*)
      die "Unknown option '$1'. Run './bin/selune mbti-refresh --help'."
      ;;
    *)
      SCAN_ARGS+=("$1")
      shift
      ;;
  esac
done

if [[ ! "$GRACE_SEC" =~ ^[0-9]+$ ]]; then
  die "--grace must be a non-negative integer (got '$GRACE_SEC')"
fi

SCAN_ROOTS=()
if [ "${#SCAN_ARGS[@]}" -gt 0 ]; then
  for raw in "${SCAN_ARGS[@]}"; do
    if [ -d "$raw" ]; then
      SCAN_ROOTS+=("$(cd -P "$raw" && pwd)")
    elif [ -d "$REPO_ROOT/$raw" ]; then
      SCAN_ROOTS+=("$(cd -P "$REPO_ROOT/$raw" && pwd)")
    else
      die "Scan path not found or not a directory: $raw"
    fi
  done
elif [ "$LIBS_ONLY" -eq 1 ]; then
  [ -d "$REPO_ROOT/libs" ] || die "libs/ directory not found under $REPO_ROOT"
  SCAN_ROOTS=("$REPO_ROOT/libs")
else
  SCAN_ROOTS=("$REPO_ROOT")
fi

find_enclosing_mod_root() {
  local dir="$1"
  local cur="$dir"
  while [ "$cur" != "/" ] && [ -n "$cur" ]; do
    if [ -f "$cur/moon.mod" ]; then
      printf '%s' "$cur"
      return 0
    fi
    if [ "$cur" = "$REPO_ROOT" ]; then
      break
    fi
    cur="$(dirname "$cur")"
  done
  return 1
}

rel_display() {
  local abs="$1"
  if [[ "$abs" == "$REPO_ROOT/"* ]]; then
    printf '%s' "${abs#"$REPO_ROOT"/}"
  else
    printf '%s' "$abs"
  fi
}

SCANNED=0
STALE_COUNT=0
FRESH_COUNT=0
ORPHAN_COUNT=0
STALE_PAIRS=()

while IFS= read -r mbti_file; do
  [ -n "$mbti_file" ] || continue
  SCANNED=$((SCANNED + 1))
  pkg_dir="$(dirname "$mbti_file")"
  mbti_mt="$(file_mtime "$mbti_file")"

  newest_mt=0
  newest_src=""
  while IFS= read -r src_file; do
    [ -n "$src_file" ] || continue
    src_mt="$(file_mtime "$src_file")"
    if [ "$src_mt" -gt "$newest_mt" ]; then
      newest_mt="$src_mt"
      newest_src="$src_file"
    fi
  done < <(find "$pkg_dir" -maxdepth 1 -type f -name '*.mbt' ! -name '*_test.mbt' ! -name '*_wbtest.mbt' 2>/dev/null | LC_ALL=C sort)

  if [ "$newest_mt" -gt $((mbti_mt + GRACE_SEC)) ]; then
    STALE_COUNT=$((STALE_COUNT + 1))
    delta=$((newest_mt - mbti_mt))
    mod_root=""
    if mod_root="$(find_enclosing_mod_root "$pkg_dir")"; then
      rel_pkg="."
      if [ "$pkg_dir" != "$mod_root" ]; then
        rel_pkg="${pkg_dir#"$mod_root"/}"
      fi
      STALE_PAIRS+=("${mod_root}"$'\t'"${rel_pkg}"$'\t'"$(rel_display "$newest_src")"$'\t'"$(rel_display "$mbti_file")"$'\t'"${delta}")
    else
      ORPHAN_COUNT=$((ORPHAN_COUNT + 1))
      echo "[mbti-refresh] [WARN] Stale .mbti has no enclosing moon.mod: $(rel_display "$mbti_file") (newest: $(rel_display "$newest_src"), +${delta}s)" >&2
    fi
  else
    FRESH_COUNT=$((FRESH_COUNT + 1))
  fi
done < <(
  for root in "${SCAN_ROOTS[@]}"; do
    find "$root" \
      \( -name '.git' -o -name '_build' -o -name '.mooncakes' -o -name '.lake' -o -name 'target' -o -name 'node_modules' -o -path "$REPO_ROOT/tools/vendor" \) -prune \
      -o -type f -name 'pkg.generated.mbti' -print
  done | LC_ALL=C sort -u
)

info "Scanned ${SCANNED} package(s): ${STALE_COUNT} stale, ${FRESH_COUNT} fresh (grace=${GRACE_SEC}s)."

if [ "$STALE_COUNT" -eq 0 ]; then
  info "All pkg.generated.mbti interfaces are up to date."
  exit 0
fi

# Sort stale entries by (mod_root, rel_pkg) so we invoke `moon info` once per stale module.
SORTED_PAIRS=()
while IFS= read -r line; do
  [ -n "$line" ] && SORTED_PAIRS+=("$line")
done < <(printf '%s\n' "${STALE_PAIRS[@]}" | LC_ALL=C sort -t $'\t' -k1,1 -k2,2)

for entry in "${SORTED_PAIRS[@]}"; do
  IFS=$'\t' read -r _mr _rp src_disp mbti_disp delta <<< "$entry"
  printf '  [STALE] %s (older than %s by %ss)\n' "$mbti_disp" "$src_disp" "$delta"
done

if [ "$CHECK_ONLY" -eq 1 ]; then
  echo "[mbti-refresh] FAIL: ${STALE_COUNT} stale pkg.generated.mbti file(s). Run './bin/selune mbti-refresh' to update." >&2
  exit 1
fi

if [ "$DRY_RUN" -eq 0 ]; then
  command -v moon >/dev/null 2>&1 || die "'moon' not found on PATH. Run './bin/selune doctor'."
fi

MODULES_REFRESHED=0
MODULES_FAILED=0
PACKAGES_REFRESHED=0
FAILED_MODULES=()

flush_module_batch() {
  local mod_root="$1"
  shift
  local pkgs=("$@")
  [ "${#pkgs[@]}" -gt 0 ] || return 0

  local mod_disp
  mod_disp="$(rel_display "$mod_root")"
  local frozen_flag=()
  if [ -d "$mod_root/.mooncakes" ] && [ -f "$mod_root/moon.lock" ]; then
    frozen_flag=(--frozen)
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    info "[DRY-RUN] (cd ${mod_disp} && moon info ${frozen_flag[*]:+${frozen_flag[*]} }${pkgs[*]})"
    return 0
  fi

  info "Refreshing ${#pkgs[@]} stale package(s) in ${mod_disp}: ${pkgs[*]}"
  local rc=0
  (
    cd "$mod_root" || exit 1
    run_scoped moon info "${frozen_flag[@]}" "${pkgs[@]}"
  ) || rc=$?

  if [ "$rc" -eq 0 ]; then
    MODULES_REFRESHED=$((MODULES_REFRESHED + 1))
    PACKAGES_REFRESHED=$((PACKAGES_REFRESHED + ${#pkgs[@]}))
  else
    MODULES_FAILED=$((MODULES_FAILED + 1))
    FAILED_MODULES+=("${mod_disp}(rc=${rc})")
    echo "[mbti-refresh] [FAIL] moon info failed in ${mod_disp} (rc=${rc})" >&2
  fi
}

cur_mod=""
cur_pkgs=()
for entry in "${SORTED_PAIRS[@]}"; do
  IFS=$'\t' read -r mod_root rel_pkg _src _mbti _delta <<< "$entry"
  if [ -n "$cur_mod" ] && [ "$mod_root" != "$cur_mod" ]; then
    flush_module_batch "$cur_mod" "${cur_pkgs[@]}"
    cur_pkgs=()
  fi
  cur_mod="$mod_root"
  cur_pkgs+=("$rel_pkg")
done
if [ -n "$cur_mod" ]; then
  flush_module_batch "$cur_mod" "${cur_pkgs[@]}"
fi

if [ "$DRY_RUN" -eq 1 ]; then
  info "Dry-run complete (${STALE_COUNT} stale package(s) reported; no files modified)."
  exit 0
fi

info "Refresh summary: ${PACKAGES_REFRESHED} package(s) across ${MODULES_REFRESHED} module(s) refreshed, ${MODULES_FAILED} module(s) failed."
if [ "$MODULES_FAILED" -gt 0 ] || [ "$ORPHAN_COUNT" -gt 0 ]; then
  [ "$MODULES_FAILED" -gt 0 ] && echo "[mbti-refresh] ERROR: failed modules: ${FAILED_MODULES[*]}" >&2
  exit 1
fi
