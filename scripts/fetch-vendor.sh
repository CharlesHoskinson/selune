#!/usr/bin/env bash
set -euo pipefail

# Reproducibly fetch or verify pinned third-party MoonBit syntax/parser vendor
# repositories using toolchain.lock as the single source of truth.
# No partial/lazy clones (GIT_NO_LAZY_FETCH=1). Never overwrites local edits.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK_FILE="$ROOT/toolchain.lock"
VENDOR="$ROOT/tools/vendor"
VERIFY_ONLY=0

usage() {
  cat <<'EOF'
Usage: scripts/fetch-vendor.sh [--verify-only] [--lock <path>]

Options:
  --verify-only   Check that all pinned vendor repos exist, have the expected
                  origin URL, have clean working trees, and match toolchain.lock
                  HEAD revisions without modifying the filesystem or network.
  --lock <path>   Path to toolchain.lock (default: <repo>/toolchain.lock).
  -h, --help      Show this help.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --verify-only)
      VERIFY_ONLY=1
      shift
      ;;
    --lock)
      if [ $# -lt 2 ]; then
        echo "[fetch-vendor] ERROR: --lock requires a path argument" >&2
        exit 2
      fi
      LOCK_FILE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "[fetch-vendor] ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ ! -f "$LOCK_FILE" ]; then
  echo "[fetch-vendor] ERROR: lock file not found: $LOCK_FILE" >&2
  exit 1
fi

export GIT_NO_LAZY_FETCH=1

# Parse a quoted 40-hex commit pin from [syntax] in toolchain.lock.
read_syntax_pin() {
  local key="$1"
  local val
  val="$(awk -v target="$key" '
    /^\[/ { in_syntax = ($0 == "[syntax]"); next }
    in_syntax && $0 ~ "^[[:space:]]*" target "[[:space:]]*=" {
      sub(/^[^=]*=[[:space:]]*"/, "", $0)
      sub(/"[[:space:]]*$/, "", $0)
      print $0
      exit
    }
  ' "$LOCK_FILE")"
  if [[ ! "$val" =~ ^[0-9a-f]{40}$ ]]; then
    echo "[fetch-vendor] ERROR: invalid or missing [syntax].$key pin in $LOCK_FILE (got: '$val')" >&2
    exit 1
  fi
  printf '%s' "$val"
}

normalize_url() {
  local u="$1"
  u="${u%.git}"
  printf '%s' "$u"
}

check_existing_repo() {
  local name="$1"
  local expected_url="$2"
  local dest="$3"

  if [ ! -d "$dest/.git" ] || ! git -C "$dest" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "[fetch-vendor] ERROR: $dest exists but is not a valid git repository" >&2
    return 1
  fi

  local actual_url
  actual_url="$(git -C "$dest" remote get-url origin 2>/dev/null || true)"
  if [ "$(normalize_url "$actual_url")" != "$(normalize_url "$expected_url")" ]; then
    echo "[fetch-vendor] ERROR: $name origin remote mismatch: expected '$expected_url', got '$actual_url'" >&2
    return 1
  fi

  local dirty
  dirty="$(git -C "$dest" status --porcelain)"
  if [ -n "$dirty" ]; then
    echo "[fetch-vendor] ERROR: $name has uncommitted local changes in $dest; refusing to overwrite" >&2
    return 1
  fi
}

verify_final_checkout() {
  local name="$1"
  local expected_url="$2"
  local expected_rev="$3"
  local dest="$4"

  check_existing_repo "$name" "$expected_url" "$dest"

  local head_rev
  head_rev="$(git -C "$dest" rev-parse HEAD)"
  if [ "$head_rev" != "$expected_rev" ]; then
    echo "[fetch-vendor] ERROR: $name HEAD mismatch: expected '$expected_rev', got '$head_rev'" >&2
    return 1
  fi
  echo "[fetch-vendor] OK $name @ $head_rev (clean, origin verified)"
}

sync_pinned() {
  local name="$1"
  local url="$2"
  local rev="$3"
  local dest="$VENDOR/$name"

  if [ "$VERIFY_ONLY" -eq 1 ]; then
    if [ ! -d "$dest" ]; then
      echo "[fetch-vendor] ERROR: missing vendor checkout $dest (expected $rev)" >&2
      return 1
    fi
    verify_final_checkout "$name" "$url" "$rev" "$dest"
    return 0
  fi

  mkdir -p "$VENDOR"
  if [ -e "$dest" ]; then
    check_existing_repo "$name" "$url" "$dest"
    local current_head
    current_head="$(git -C "$dest" rev-parse HEAD)"
    if [ "$current_head" != "$rev" ]; then
      echo "[fetch-vendor] fetching $name -> $rev"
      git -C "$dest" fetch origin --quiet
      git -C "$dest" checkout --detach --quiet "$rev"
    fi
  else
    echo "[fetch-vendor] cloning $name -> $rev"
    git clone --no-checkout "$url" "$dest"
    git -C "$dest" checkout --detach --quiet "$rev"
  fi

  verify_final_checkout "$name" "$url" "$rev" "$dest"
}

TS_REV="$(read_syntax_pin "tree_sitter_moonbit")"
PARSER_REV="$(read_syntax_pin "moonbit_parser")"
GUIDE_REV="$(read_syntax_pin "moonbit_agent_guide")"

sync_pinned "tree-sitter-moonbit" "https://github.com/moonbitlang/tree-sitter-moonbit.git" "$TS_REV"
sync_pinned "parser"              "https://github.com/moonbitlang/parser.git"              "$PARSER_REV"
sync_pinned "moonbit-agent-guide" "https://github.com/moonbitlang/moonbit-agent-guide.git" "$GUIDE_REV"

if [ "$VERIFY_ONLY" -eq 1 ]; then
  echo "[fetch-vendor] verified all vendor checkouts match $LOCK_FILE."
else
  echo "[fetch-vendor] all vendor repositories checked out and verified against $LOCK_FILE."
fi
