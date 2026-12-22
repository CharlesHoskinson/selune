#!/usr/bin/env bash
set -euo pipefail

# Selûne Environment & Toolchain Doctor (Tier 0 / Tier 1 / Tier 2)
# Probes required and optional dependencies without crashing when optional tools
# are missing, verifies toolchain.lock SHA-256 and tools/vendor/ pins, and
# prints exact actionable fix commands.
#
# Usage:
#   scripts/doctor.sh [--json] [--strict-tier 0|1|2] [--lock <path>]

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK_FILE="$ROOT/toolchain.lock"
JSON_MODE=0
STRICT_TIER=0
STRICT_EXPLICIT=0
TMP_SQLITE_DIR=""

cleanup_doctor_tmp() {
  if [ -n "${TMP_SQLITE_DIR:-}" ] && [ -d "$TMP_SQLITE_DIR" ]; then
    rm -rf "${TMP_SQLITE_DIR:?}"
  fi
}
trap cleanup_doctor_tmp EXIT

usage() {
  cat <<'EOF'
Usage: scripts/doctor.sh [OPTIONS]

Options:
  --json                 Emit machine-readable JSON report to stdout.
  --strict-tier <0|1|2>  Exit non-zero if required tools for Tier <= N are missing or mismatch toolchain.lock (default: 0).
  --lock <path>          Path to toolchain.lock (default: <repo>/toolchain.lock).
  -h, --help             Show this help message.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --json)
      JSON_MODE=1
      shift
      ;;
    --strict-tier)
      if [ $# -lt 2 ]; then
        echo "[doctor] ERROR: --strict-tier requires 0, 1, or 2" >&2
        exit 2
      fi
      STRICT_TIER="$2"
      STRICT_EXPLICIT=1
      shift 2
      ;;
    --lock)
      if [ $# -lt 2 ]; then
        echo "[doctor] ERROR: --lock requires a path argument" >&2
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
      echo "[doctor] ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

case "$STRICT_TIER" in
  0|1|2) ;;
  *)
    echo "[doctor] ERROR: --strict-tier must be 0, 1, or 2 (got '$STRICT_TIER')" >&2
    exit 2
    ;;
esac

# Capture caller PATH before augmenting with standard user tool bins.
# bin/selune prepends tool dirs before exec-ing the doctor; it passes the caller's PATH here.
ORIG_PATH="${SELUNE_ORIG_PATH:-${PATH:-}}"
PATH_HINTS=()

prepend_if_dir_missing() {
  local dir="$1"
  local label="$2"
  if [ -d "$dir" ]; then
    case ":$PATH:" in
      *":$dir:"*) ;;
      *)
        PATH="$dir:$PATH"
        PATH_HINTS+=("Add $dir to PATH ($label): export PATH=\"$dir:\$PATH\"")
        ;;
    esac
  fi
}

prepend_if_dir_missing "$HOME/.moon/bin" "MoonBit"
prepend_if_dir_missing "$HOME/.local/bin" "Z3/CVC5/Quint/Graphify"
prepend_if_dir_missing "$HOME/.elan/bin" "Lean 4"
prepend_if_dir_missing "$HOME/.cargo/bin" "Cargo/DrWatt"
export PATH

# Platform detection
OS_NAME="$(uname -s 2>/dev/null || echo unknown)"
ARCH_NAME="$(uname -m 2>/dev/null || echo unknown)"
IS_WSL="false"
if [ "$OS_NAME" = "Linux" ] && [ -r /proc/version ] && grep -qiE "microsoft|wsl" /proc/version 2>/dev/null; then
  IS_WSL="true"
fi

FS_TYPE="unknown"
if command -v stat >/dev/null 2>&1; then
  if [ "$OS_NAME" = "Linux" ]; then
    FS_TYPE="$(stat -f -c '%T' "$ROOT" 2>/dev/null || echo unknown)"
  elif [ "$OS_NAME" = "Darwin" ]; then
    FS_TYPE="$(stat -f '%T' "$ROOT" 2>/dev/null || echo apfs)"
  fi
fi

# Colors (disabled when non-TTY, --json, or NO_COLOR set)
C_RESET="" C_BOLD="" C_GREEN="" C_YELLOW="" C_RED="" C_CYAN="" C_DIM=""
if [ "$JSON_MODE" -eq 0 ] && [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'
  C_RED=$'\033[31m'
  C_CYAN=$'\033[36m'
  C_DIM=$'\033[2m'
fi

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

read_lock_val() {
  local section="$1"
  local key="$2"
  if [ ! -f "$LOCK_FILE" ]; then
    return 0
  fi
  awk -v sec="[$section]" -v target="$key" '
    /^\[/ { in_sec = ($0 == sec); next }
    in_sec && $0 ~ "^[[:space:]]*" target "[[:space:]]*=" {
      sub(/^[^=]*=[[:space:]]*/, "", $0)
      gsub(/^"|"[[:space:]]*$/, "", $0)
      print $0
      exit
    }
  ' "$LOCK_FILE"
}

compute_sha256() {
  local file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$file" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$file" | awk '{print $1}'
  elif command -v openssl >/dev/null 2>&1; then
    openssl dgst -sha256 "$file" | awk '{print $NF}'
  else
    printf 'unavailable'
  fi
}

# Version comparison: returns 0 if actual >= min_ver (major.minor)
ver_ge() {
  local actual="$1"
  local required="$2"
  local a_maj a_min r_maj r_min
  a_maj="$(printf '%s' "$actual" | awk -F. '{print ($1+0)}')"
  a_min="$(printf '%s' "$actual" | awk -F. '{print ($2+0)}')"
  r_maj="$(printf '%s' "$required" | awk -F. '{print ($1+0)}')"
  r_min="$(printf '%s' "$required" | awk -F. '{print ($2+0)}')"
  if [ "$a_maj" -gt "$r_maj" ]; then return 0; fi
  if [ "$a_maj" -eq "$r_maj" ] && [ "$a_min" -ge "$r_min" ]; then return 0; fi
  return 1
}

# Accumulators for JSON and tier readiness
TIER0_JSON=()
TIER1_JSON=()
TIER2_JSON=()
TIER0_MISSING_REQ=0
TIER1_MISSING_REQ=0
TIER2_MISSING_REQ=0
FIX_COMMANDS=()

add_fix() {
  local cmd="$1"
  local existing
  for existing in "${FIX_COMMANDS[@]:-}"; do
    if [ "$existing" = "$cmd" ]; then
      return 0
    fi
  done
  FIX_COMMANDS+=("$cmd")
}

record_check() {
  local tier="$1"
  local name="$2"
  local required="$3"   # required | optional
  local status="$4"     # ok | warn | fail | missing | skipped
  local version="$5"
  local path_val="$6"
  local pinned="$7"
  local fix="$8"
  local detail="$9"

  local entry
  entry="{\"name\":\"$(json_escape "$name")\",\"required\":$([ "$required" = "required" ] && echo true || echo false),\"status\":\"$(json_escape "$status")\",\"version\":\"$(json_escape "$version")\",\"path\":\"$(json_escape "$path_val")\",\"pinned\":\"$(json_escape "$pinned")\",\"detail\":\"$(json_escape "$detail")\",\"fix\":\"$(json_escape "$fix")\"}"

  case "$tier" in
    0)
      TIER0_JSON+=("$entry")
      if [ "$required" = "required" ] && { [ "$status" = "missing" ] || [ "$status" = "fail" ]; }; then
        TIER0_MISSING_REQ=$((TIER0_MISSING_REQ + 1))
      fi
      ;;
    1)
      TIER1_JSON+=("$entry")
      if [ "$required" = "required" ] && { [ "$status" = "missing" ] || [ "$status" = "fail" ]; }; then
        TIER1_MISSING_REQ=$((TIER1_MISSING_REQ + 1))
      fi
      ;;
    2)
      TIER2_JSON+=("$entry")
      if [ "$required" = "required" ] && { [ "$status" = "missing" ] || [ "$status" = "fail" ]; }; then
        TIER2_MISSING_REQ=$((TIER2_MISSING_REQ + 1))
      fi
      ;;
  esac

  if [ -n "$fix" ] && [ "$status" != "ok" ]; then
    add_fix "$fix"
  fi
}

# ============================================================================
# Probe Tier 0 — 2-Minute Core (MoonBit 1.0 RC1 — Zero Python)
# ============================================================================
PIN_MOON="$(read_lock_val moonbit moon)"
PIN_MOONC="$(read_lock_val moonbit toolchain)"

MOON_BIN="$(command -v moon 2>/dev/null || true)"
if [ -n "$MOON_BIN" ]; then
  MOON_VER="$(moon version 2>/dev/null | head -n 1 || true)"
  MOON_VER_NORM="${MOON_VER#moon }"
  if [ -n "$PIN_MOON" ] && [ "$MOON_VER_NORM" = "$PIN_MOON" ]; then
    record_check 0 "moon" "required" "ok" "$MOON_VER" "$MOON_BIN" "$PIN_MOON" "" "Matches toolchain.lock pin"
  elif [ -n "$PIN_MOON" ] && [ "$STRICT_EXPLICIT" -eq 1 ]; then
    record_check 0 "moon" "required" "fail" "$MOON_VER" "$MOON_BIN" "$PIN_MOON" \
      'moon upgrade' \
      "Moon CLI version ($MOON_VER_NORM) differs from toolchain.lock ($PIN_MOON) under --strict-tier $STRICT_TIER"
  elif [ -n "$PIN_MOON" ]; then
    record_check 0 "moon" "required" "warn" "$MOON_VER" "$MOON_BIN" "$PIN_MOON" \
      'moon upgrade' \
      "Moon CLI version ($MOON_VER_NORM) differs from toolchain.lock ($PIN_MOON); fails under --strict-tier 0/1/2"
  else
    record_check 0 "moon" "required" "ok" "$MOON_VER" "$MOON_BIN" "$PIN_MOON" "" "MoonBit build system"
  fi
else
  record_check 0 "moon" "required" "missing" "" "" "$PIN_MOON" \
    'curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash && export PATH="$HOME/.moon/bin:$PATH"' \
    "MoonBit build system not found"
fi

MOONC_BIN="$(command -v moonc 2>/dev/null || true)"
if [ -n "$MOONC_BIN" ]; then
  MOONC_VER="$(moonc -v 2>/dev/null | head -n 1 || true)"
  if [ -n "$PIN_MOONC" ] && printf '%s' "$MOONC_VER" | grep -Fq "$PIN_MOONC"; then
    record_check 0 "moonc" "required" "ok" "$MOONC_VER" "$MOONC_BIN" "$PIN_MOONC" "" "Matches toolchain.lock pin"
  elif [ "$STRICT_EXPLICIT" -eq 1 ] || [ "$STRICT_TIER" -ge 1 ]; then
    record_check 0 "moonc" "required" "fail" "$MOONC_VER" "$MOONC_BIN" "$PIN_MOONC" \
      'moon upgrade' \
      "Compiler version differs from toolchain.lock ($PIN_MOONC) under --strict-tier $STRICT_TIER"
  else
    record_check 0 "moonc" "required" "warn" "$MOONC_VER" "$MOONC_BIN" "$PIN_MOONC" \
      'moon upgrade' \
      "Compiler version differs from toolchain.lock ($PIN_MOONC)"
  fi
else
  record_check 0 "moonc" "required" "missing" "" "" "$PIN_MOONC" \
    'curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash' \
    "MoonBit compiler not found"
fi

# Zero-Python platform: Selûne runs 100% pure MoonBit 1.0 RC1 (zero Python files or hooks).

# ============================================================================
# Probe Tier 1 — Local Agent Workflow (Git >= 2.51, Node >= 22, bwrap, sqlite3, clang)
# ============================================================================
PIN_NODE="$(read_lock_val platform node)"
PIN_SQLITE="$(read_lock_val platform sqlite3)"
PIN_BWRAP="$(read_lock_val platform bubblewrap)"
PIN_CLANG="$(read_lock_val platform clang)"
PIN_TS_CLI="$(read_lock_val syntax tree_sitter_cli)"

GIT_BIN="$(command -v git 2>/dev/null || true)"
if [ -n "$GIT_BIN" ]; then
  GIT_VER="$(git --version 2>/dev/null | awk '{print $3}' || true)"
  if [ -n "$GIT_VER" ] && ver_ge "$GIT_VER" "2.51"; then
    record_check 1 "git" "required" "ok" "$GIT_VER" "$GIT_BIN" ">=2.51" "" "Supports git merge-tree --write-tree"
  elif [ -n "$GIT_VER" ] && ver_ge "$GIT_VER" "2.38"; then
    # Before 2.51, `git gc` passes packed refs to the reference-transaction hook, so the
    # cells hub hook vetoes the collector's `prune_now` (libs/cells W9.2).
    GIT_ST="warn"
    [ "$STRICT_TIER" -ge 1 ] && GIT_ST="fail"
    record_check 1 "git" "required" "$GIT_ST" "$GIT_VER" "$GIT_BIN" ">=2.51" \
      'Upgrade Git to >= 2.51 (macOS: brew install git; Debian 13: apt install -t trixie-backports git)' \
      "Git < 2.51 runs the reference-transaction hook during gc; cells prune_now fails; fails under --strict-tier 1/2"
  else
    record_check 1 "git" "required" "fail" "$GIT_VER" "$GIT_BIN" ">=2.51" \
      'Upgrade Git to >= 2.51 (merge-tree --write-tree needs 2.38; cells gc needs 2.51)' \
      "Git < 2.38 lacks merge-tree --write-tree"
  fi
else
  record_check 1 "git" "required" "missing" "" "" ">=2.51" \
    'Install Git >= 2.51 via your OS package manager' \
    "Git not found"
fi

NODE_BIN="$(command -v node 2>/dev/null || true)"
if [ -n "$NODE_BIN" ]; then
  NODE_VER="$(node --version 2>/dev/null | sed 's/^v//' || true)"
  if [ -n "$NODE_VER" ] && ver_ge "$NODE_VER" "22.0"; then
    if [ -n "$PIN_NODE" ] && [ "$NODE_VER" != "$PIN_NODE" ]; then
      NODE_FIX="Ensure pinned Node $PIN_NODE precedes /usr/bin/node on PATH (e.g. export PATH=\"\$HOME/.local/share/mise/shims:\$PATH\" or mise use node@$PIN_NODE)"
      if [ "$STRICT_TIER" -ge 1 ]; then
        record_check 1 "node" "required" "fail" "$NODE_VER" "$NODE_BIN" "$PIN_NODE" \
          "$NODE_FIX" \
          "Node $NODE_VER mismatches toolchain.lock pin ($PIN_NODE) under --strict-tier $STRICT_TIER"
      else
        record_check 1 "node" "required" "warn" "$NODE_VER" "$NODE_BIN" "$PIN_NODE" \
          "$NODE_FIX" \
          "Node >= 22 works for MCP, but differs from lock pin ($PIN_NODE); fails under --strict-tier 1/2"
      fi
    else
      record_check 1 "node" "required" "ok" "$NODE_VER" "$NODE_BIN" "$PIN_NODE" "" "Matches lock pin (MCP server & Quint runtime)"
    fi
  else
    record_check 1 "node" "required" "fail" "$NODE_VER" "$NODE_BIN" "$PIN_NODE" \
      "Install Node >= 22 (pinned: $PIN_NODE via mise/nvm)" \
      "Node >= 22 required for stateless MCP server (found $NODE_VER)"
  fi
else
  record_check 1 "node" "required" "missing" "" "" "$PIN_NODE" \
    "Install Node >= 22 (pinned: $PIN_NODE via mise/nvm)" \
    "Node.js not found"
fi

BWRAP_BIN="$(command -v bwrap 2>/dev/null || true)"
if [ "$OS_NAME" = "Linux" ]; then
  if [ "$PIN_BWRAP" = "0.13.1" ]; then
    BWRAP_SRC_SNIPPET="curl -fsSLO https://github.com/containers/bubblewrap/releases/download/v${PIN_BWRAP}/bubblewrap-${PIN_BWRAP}.tar.xz && echo '0e85c8702248b8dd64144f594147553650cdd0e4c951690345faace79c217c4d  bubblewrap-${PIN_BWRAP}.tar.xz' | sha256sum -c - && tar -xJf bubblewrap-${PIN_BWRAP}.tar.xz && (cd bubblewrap-${PIN_BWRAP} && meson setup _build --prefix=/usr/local -Dman=disabled -Dtests=false -Dselinux=disabled && meson compile -C _build && sudo meson install -C _build)"
  else
    BWRAP_SRC_SNIPPET="curl -fsSLO https://github.com/containers/bubblewrap/releases/download/v${PIN_BWRAP}/bubblewrap-${PIN_BWRAP}.tar.xz && tar -xJf bubblewrap-${PIN_BWRAP}.tar.xz && (cd bubblewrap-${PIN_BWRAP} && meson setup _build --prefix=/usr/local -Dman=disabled -Dtests=false -Dselinux=disabled && meson compile -C _build && sudo meson install -C _build)"
  fi
  BWRAP_FIX="Install pinned bubblewrap ${PIN_BWRAP}: Arch: sudo pacman -S bubblewrap | Fedora: sudo dnf install bubblewrap | Debian/Ubuntu (distro apt ships older bwrap; install build deps 'sudo apt-get install -y meson ninja-build pkg-config libcap-dev gcc xz-utils curl' then build v${PIN_BWRAP} from source): ${BWRAP_SRC_SNIPPET}"
  if [ -n "$BWRAP_BIN" ]; then
    BWRAP_VER="$(bwrap --version 2>/dev/null | awk '{print $NF}' || true)"
    if [ -n "$PIN_BWRAP" ] && [ "$BWRAP_VER" != "$PIN_BWRAP" ]; then
      if [ "$STRICT_TIER" -ge 1 ]; then
        record_check 1 "bwrap" "required" "fail" "$BWRAP_VER" "$BWRAP_BIN" "$PIN_BWRAP" \
          "$BWRAP_FIX" \
          "bwrap $BWRAP_VER mismatches toolchain.lock pin ($PIN_BWRAP) under --strict-tier $STRICT_TIER"
      else
        record_check 1 "bwrap" "required" "warn" "$BWRAP_VER" "$BWRAP_BIN" "$PIN_BWRAP" \
          "$BWRAP_FIX" \
          "bwrap $BWRAP_VER differs from toolchain.lock pin ($PIN_BWRAP); fails under --strict-tier 1/2"
      fi
    else
      record_check 1 "bwrap" "required" "ok" "$BWRAP_VER" "$BWRAP_BIN" "$PIN_BWRAP" "" "Hermetic Linux namespace sandbox (Wall of Moonlight)"
    fi
  else
    record_check 1 "bwrap" "required" "missing" "" "" "$PIN_BWRAP" \
      "$BWRAP_FIX" \
      "Required on Linux for sandboxed validation & worktree cell isolation"
  fi
else
  record_check 1 "bwrap" "optional" "skipped" "" "" "$PIN_BWRAP" \
    'Linux-only namespace sandbox; use Linux/WSL2 or container for hermetic sandbox tests' \
    "Not applicable on $OS_NAME (Linux-only; Tier 0/1 pure libs still work)"
fi

CC_BIN="$(command -v clang 2>/dev/null || command -v cc 2>/dev/null || command -v gcc 2>/dev/null || true)"
if [ -n "$CC_BIN" ]; then
  CC_VER="$("$CC_BIN" --version 2>/dev/null | head -n 1 || true)"
  probe_dir=$(mktemp -d "${TMPDIR:-/tmp}/selune-doctor-cc-XXXXXXXX")
  if "$CC_BIN" -x c - -o "$probe_dir/probe" >/dev/null 2>&1 <<'C' && [ -x "$probe_dir/probe" ]; then
#include <errno.h>
#include <stdio.h>
int main(void) { errno = 0; return puts("ready") < 0 || errno != 0; }
C
    record_check 1 "c-compiler" "required" "ok" "$CC_VER" "$CC_BIN" "clang $PIN_CLANG" "" "C compile and link probe passed with libc headers"
  else
    record_check 1 "c-compiler" "required" "missing" "$CC_VER" "$CC_BIN" "clang $PIN_CLANG" \
      'Install libc development headers and a linker, or use Containerfile --target tier1' \
      "Compiler found but a C program with errno.h and stdio.h could not be linked"
  fi
  rm -rf "${probe_dir:?}"
else
  record_check 1 "c-compiler" "required" "missing" "" "" "clang $PIN_CLANG" \
    'Install a C compiler (Arch: sudo pacman -S clang | Debian/Ubuntu: sudo apt-get install -y clang | Fedora: sudo dnf install clang | macOS: xcode-select --install)' \
    "Required for Tier 1 native builds/tests (./bin/selune test, native CLIs, C stubs)"
fi

if [ -n "$CC_BIN" ]; then
  TMP_SQLITE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/selune-doctor-sqlite-XXXXXX")"
  TMP_SQLITE_BIN="$TMP_SQLITE_DIR/sqlite_probe"
  if "$CC_BIN" -x c - -lsqlite3 -o "$TMP_SQLITE_BIN" >/dev/null 2>&1 <<'EOF'
#include <stdio.h>
#include <sqlite3.h>
int main(void) {
  if (sqlite3_libversion_number() <= 0) return 1;
  printf("%s\n", sqlite3_libversion());
  return 0;
}
EOF
  then
    LIBSQLITE_VER="$("$TMP_SQLITE_BIN" 2>/dev/null | head -n 1 || true)"
    record_check 1 "libsqlite3" "required" "ok" "${LIBSQLITE_VER:-linked}" "$CC_BIN -lsqlite3" "$PIN_SQLITE" "" "sqlite3.h + -lsqlite3 compile/link probe passed"
  else
    record_check 1 "libsqlite3" "required" "missing" "" "" "$PIN_SQLITE" \
      'Install SQLite development headers and library (Arch: sudo pacman -S sqlite | Debian/Ubuntu: sudo apt-get install -y libsqlite3-dev | Fedora: sudo dnf install sqlite-devel | macOS: brew install sqlite)' \
      "C compile/link probe for <sqlite3.h> and -lsqlite3 failed (required for facts, cells, export, validate, knowledge)"
  fi
else
  record_check 1 "libsqlite3" "required" "missing" "" "" "$PIN_SQLITE" \
    'Install a C compiler and SQLite dev headers (Arch: sudo pacman -S clang sqlite | Debian/Ubuntu: sudo apt-get install -y clang libsqlite3-dev | Fedora: sudo dnf install clang sqlite-devel | macOS: xcode-select --install)' \
    "Cannot probe <sqlite3.h> and -lsqlite3 without a C compiler"
fi

SQLITE_BIN="$(command -v sqlite3 2>/dev/null || true)"
if [ -n "$SQLITE_BIN" ]; then
  SQLITE_VER="$(sqlite3 --version 2>/dev/null | awk '{print $1}' || true)"
  record_check 1 "sqlite3" "optional" "ok" "$SQLITE_VER" "$SQLITE_BIN" "$PIN_SQLITE" "" "Optional SQLite CLI for inspecting fact stores"
else
  record_check 1 "sqlite3" "optional" "warn" "" "" "$PIN_SQLITE" \
    'Optional: install sqlite3 CLI for inspecting DBs interactively (native binaries link libsqlite3 directly)' \
    "Optional CLI missing (native libsqlite3 is probed separately above)"
fi

TS_BIN="$(command -v tree-sitter 2>/dev/null || true)"
if [ -n "$TS_BIN" ]; then
  TS_VER="$(tree-sitter --version 2>/dev/null | awk '{print $2}' || true)"
  record_check 1 "tree-sitter" "optional" "ok" "$TS_VER" "$TS_BIN" "$PIN_TS_CLI" "" "Tree-sitter CLI for grammar checks"
else
  record_check 1 "tree-sitter" "optional" "warn" "" "" "$PIN_TS_CLI" \
    'Install tree-sitter CLI (optional; libs/syntax embeds vendored parser.c)' \
    "Optional CLI not found"
fi

if [ "$OS_NAME" = "Linux" ]; then
  if command -v systemd-run >/dev/null 2>&1; then
    record_check 1 "systemd-run" "optional" "ok" "available" "$(command -v systemd-run)" "cgroup-v2" "" "Memory-capped user scopes supported (fs=$FS_TYPE)"
  else
    record_check 1 "systemd-run" "optional" "warn" "" "" "cgroup-v2" \
      'systemd user session unavailable; ./bin/selune falls back to plain execution' \
      "Optional cgroup-v2 memory cap wrapper unavailable"
  fi
else
  record_check 1 "systemd-run" "optional" "skipped" "" "" "cgroup-v2" "" "Linux-only (./bin/selune runs directly on $OS_NAME)"
fi

# ============================================================================
# Probe Tier 2 — Formal Verification & Optional Knowledge Layers
# ============================================================================
PIN_QUINT="$(read_lock_val platform quint)"
PIN_LEAN="$(read_lock_val verification lean)"
PIN_LEAN_COMMIT="$(read_lock_val verification lean_commit)"
PIN_VEIL_REV="$(read_lock_val verification veil_rev)"
PIN_GRAPHIFY="$(read_lock_val platform graphify)"

# Same pin reader as bin/selune read_pinned_solver_version (moon prove's why3 config).
read_pinned_solver_version() {
  local solver_name="$1"
  [ -f "$LOCK_FILE" ] || return 0
  awk -v s="$solver_name" '
    /^[[:space:]]*solvers[[:space:]]*=/ {
      line = $0
      while (match(line, /"[a-zA-Z0-9_-]+[[:space:]]+[0-9]+\.[0-9]+\.[0-9]+"/)) {
        tok = substr(line, RSTART + 1, RLENGTH - 2)
        split(tok, parts, /[[:space:]]+/)
        if (tolower(parts[1]) == tolower(s)) {
          print parts[2]
          exit
        }
        line = substr(line, RSTART + RLENGTH)
      }
    }
  ' "$LOCK_FILE"
}
PIN_Z3="$(read_pinned_solver_version z3)"
PIN_CVC5="$(read_pinned_solver_version cvc5)"
SOLVER_PINS="z3 ${PIN_Z3:-unpinned}, cvc5 ${PIN_CVC5:-unpinned}"

SOLVERS_FOUND=()
Z3_VER=""
CVC5_VER=""
Z3_BIN="$(command -v z3 2>/dev/null || true)"
if [ -n "$Z3_BIN" ]; then
  Z3_VER="$(z3 --version 2>/dev/null | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
  SOLVERS_FOUND+=("z3 $Z3_VER")
fi
CVC5_BIN="$(command -v cvc5 2>/dev/null || true)"
if [ -n "$CVC5_BIN" ]; then
  CVC5_VER="$(cvc5 --version 2>/dev/null | head -n 1 | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
  SOLVERS_FOUND+=("cvc5 $CVC5_VER")
fi
AE_BIN="$(command -v alt-ergo 2>/dev/null || true)"
if [ -n "$AE_BIN" ]; then
  AE_VER="$(alt-ergo --version 2>/dev/null | head -n 1 || true)"
  SOLVERS_FOUND+=("alt-ergo $AE_VER")
fi

# Mirror bin/selune build_custom_why3_config: a pinned z3 that is missing or differs is a
# refusal even when cvc5 is present; cvc5 is checked only when it is installed.
SOLVER_REFUSAL=""
if [ -f "$LOCK_FILE" ] && [ "${SELUNE_ALLOW_UNPINNED_SOLVER:-0}" != "1" ]; then
  if [ -n "$PIN_Z3" ] && { [ -z "$Z3_VER" ] || [ "$Z3_VER" != "$PIN_Z3" ]; }; then
    SOLVER_REFUSAL="z3 ${Z3_VER:-missing} differs from toolchain.lock pin $PIN_Z3"
  fi
  if [ -n "$PIN_CVC5" ] && [ -n "$CVC5_VER" ] && [ "$CVC5_VER" != "$PIN_CVC5" ]; then
    SOLVER_REFUSAL="${SOLVER_REFUSAL:+$SOLVER_REFUSAL; }cvc5 $CVC5_VER differs from toolchain.lock pin $PIN_CVC5"
  fi
fi

if [ "${#SOLVERS_FOUND[@]}" -gt 0 ]; then
  SOLVERS_STR=""
  for _s in "${SOLVERS_FOUND[@]}"; do
    SOLVERS_STR="${SOLVERS_STR:+$SOLVERS_STR, }$_s"
  done
  if [ -n "$SOLVER_REFUSAL" ]; then
    SOLVER_ST="warn"
    [ "$STRICT_TIER" -ge 2 ] && SOLVER_ST="fail"
    record_check 2 "smt-solvers" "required" "$SOLVER_ST" "$SOLVERS_STR" "${Z3_BIN:-${CVC5_BIN:-$AE_BIN}}" "$SOLVER_PINS" \
      "Install the pinned solvers ($SOLVER_PINS) into ~/.local/bin (https://github.com/Z3Prover/z3/releases, https://github.com/cvc5/cvc5/releases)" \
      "moon prove refuses: $SOLVER_REFUSAL (override only with SELUNE_ALLOW_UNPINNED_SOLVER=1)"
  elif [ "${SELUNE_ALLOW_UNPINNED_SOLVER:-0}" = "1" ]; then
    record_check 2 "smt-solvers" "required" "warn" "$SOLVERS_STR" "${Z3_BIN:-${CVC5_BIN:-$AE_BIN}}" "$SOLVER_PINS" "" \
      "SELUNE_ALLOW_UNPINNED_SOLVER=1 is set: solver pins are not enforced"
  else
    record_check 2 "smt-solvers" "required" "ok" "$SOLVERS_STR" "${Z3_BIN:-${CVC5_BIN:-$AE_BIN}}" "$SOLVER_PINS" "" "Live moon prove discharging enabled (solvers match toolchain.lock)"
  fi
else
  record_check 2 "smt-solvers" "required" "missing" "" "" "$SOLVER_PINS" \
    'Install z3 or cvc5 into ~/.local/bin (https://github.com/Z3Prover/z3/releases or https://github.com/cvc5/cvc5/releases)' \
    "No SMT solver found (moon prove reports tool-error/missing_solver until z3/cvc5/alt-ergo is installed)"
fi

# --- Lock coverage, arch, and pinned-binary checks (R1) ---
HOST_LOCK_ARCH="linux_${ARCH_NAME}"
case "$ARCH_NAME" in x86_64) HOST_LOCK_ARCH="linux_x86_64" ;; aarch64|arm64) HOST_LOCK_ARCH="linux_aarch64" ;; esac
PIN_ARCHES="$(read_lock_val moonbit arches)"
HOST_ARCH_LABEL="linux-${ARCH_NAME}"
case "$ARCH_NAME" in aarch64|arm64) HOST_ARCH_LABEL="linux-aarch64" ;; esac
if [ -n "$PIN_ARCHES" ] && printf '%s' "$PIN_ARCHES" | grep -Fq "$HOST_ARCH_LABEL"; then
  record_check 1 "lock-arch" "required" "ok" "$HOST_ARCH_LABEL" "$LOCK_FILE" "$PIN_ARCHES" "" "Host arch is listed in toolchain.lock [moonbit] arches"
elif [ -n "$PIN_ARCHES" ]; then
  record_check 1 "lock-arch" "required" "fail" "$HOST_ARCH_LABEL" "$LOCK_FILE" "$PIN_ARCHES" "Add $HOST_ARCH_LABEL to [moonbit] arches in toolchain.lock" "Host arch $HOST_ARCH_LABEL is not listed in toolchain.lock arches ($PIN_ARCHES)"
else
  record_check 1 "lock-arch" "required" "fail" "$HOST_ARCH_LABEL" "$LOCK_FILE" "arches" "Add arches to [moonbit] in toolchain.lock" "toolchain.lock has no [moonbit] arches key"
fi

lock_has_key() { [ -n "$(read_lock_val "$1" "$2")" ]; }
GATE_COVERAGE_MISSING=""
for spec in "moonbit moon" "moonbit toolchain" "verification lean" "verification why3" "verification veil_rev" "syntax tree_sitter_cli" "platform node" "platform clang" "platform sqlite3" "platform bubblewrap" "platform quint" "platform graphify" "clang version" "clang release_tag" "clang archive_linux_x86_64" "clang archive_sha256_linux_x86_64" "clang binary_sha256_linux_x86_64" "clang binary_sha256_linux_aarch64" "cbmc version" "bitwuzla version" "z3 version" "cvc5 version" "jasmin version" "jasmin ocaml" "easycrypt version" "binsec version" "binsec git_commit" "drwatt git_commit" "drwatt version_string" "chromium chromium_version" "chromium playwright_package_version" "chromium runtime_lock" "ci-actions actions_checkout" "ci-actions actions_checkout_tag" "ci-actions actions_setup_node" "ci-actions actions_setup_node_tag" "ci-actions actions_cache" "ci-actions actions_cache_tag" "ci-actions actions_upload_artifact" "ci-actions actions_upload_artifact_tag" "ci-actions actions_upload_pages_artifact" "ci-actions actions_upload_pages_artifact_tag" "ci-actions actions_configure_pages" "ci-actions actions_configure_pages_tag" "ci-actions actions_deploy_pages" "ci-actions actions_deploy_pages_tag"; do
  set -- $spec
  lock_has_key "$1" "$2" || GATE_COVERAGE_MISSING="${GATE_COVERAGE_MISSING:+$GATE_COVERAGE_MISSING, }$1.$2"
done
PIN_BITWUZLA="$(read_lock_val bitwuzla version)"
[ -n "$PIN_BITWUZLA" ] || GATE_COVERAGE_MISSING="${GATE_COVERAGE_MISSING:+$GATE_COVERAGE_MISSING, }verification.solvers(bitwuzla)"
if [ -z "$GATE_COVERAGE_MISSING" ]; then
  record_check 2 "lock-coverage" "required" "ok" "complete" "$LOCK_FILE" "all gate tools" "" "Every tool the gates call has a toolchain.lock entry"
else
  record_check 2 "lock-coverage" "required" "fail" "incomplete" "$LOCK_FILE" "all gate tools" "Add the missing entries to toolchain.lock" "Gate tools missing from toolchain.lock: $GATE_COVERAGE_MISSING"
fi

check_pinned_binary() {
  local name="$1" section="$2" bin_path="$3" ver_out="$4"
  local pin_ver pin_sha actual_ver="" actual_sha="" st="missing" detail=""
  pin_ver="$(read_lock_val "$section" version)"
  pin_sha="$(read_lock_val "$section" "binary_sha256_${HOST_LOCK_ARCH}")"
  if [ -n "$bin_path" ] && [ -x "$bin_path" ]; then
    actual_ver="$(printf '%s' "$ver_out" | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
    actual_sha="$(compute_sha256 "$bin_path")"
    if [ "$pin_sha" = "NEEDS-RUN" ]; then st="warn"; detail="Binary present but lock sha256 for $HOST_LOCK_ARCH is NEEDS-RUN"
    elif [ -n "$pin_ver" ] && [ "$actual_ver" != "$pin_ver" ]; then st="warn"; [ "$STRICT_TIER" -ge 2 ] && st="fail"; detail="$name $actual_ver differs from lock pin $pin_ver at $bin_path"
    elif [ -n "$pin_sha" ] && [ "$actual_sha" != "$pin_sha" ]; then st="warn"; [ "$STRICT_TIER" -ge 2 ] && st="fail"; detail="$name sha256 $actual_sha differs from lock $pin_sha"
    else st="ok"; detail="$name matches lock version and sha256 ($HOST_LOCK_ARCH)"; fi
    record_check 2 "$name" "required" "$st" "${actual_ver:-$ver_out}" "$bin_path" "${pin_ver} sha256:${pin_sha}" "" "$detail"
  else
    record_check 2 "$name" "required" "missing" "" "${bin_path:-}" "${pin_ver} sha256:${pin_sha}" "Install $name $pin_ver (see docs/TOOLCHAIN-FACTS.md)" "$name binary not found (checked explicit candidate/PATH locations)"
  fi
}
CBMC_BIN_DOCTOR="$(command -v cbmc 2>/dev/null || true)"; [ -x "$CBMC_BIN_DOCTOR" ] || CBMC_BIN_DOCTOR="$HOME/.local/bin/cbmc"
check_pinned_binary "cbmc" "cbmc" "$CBMC_BIN_DOCTOR" "$([ -x "$CBMC_BIN_DOCTOR" ] && "$CBMC_BIN_DOCTOR" --version 2>/dev/null | head -n 1 || true)"
BITWUZLA_CAND="$HOME/.cache/selune-candidates/bitwuzla-${PIN_BITWUZLA:-0.11.1}/Bitwuzla-Linux-x86_64-static/bin/bitwuzla"
BITWUZLA_BIN_DOCTOR="$BITWUZLA_CAND"; [ -x "$BITWUZLA_BIN_DOCTOR" ] || BITWUZLA_BIN_DOCTOR="$(command -v bitwuzla 2>/dev/null || echo "$HOME/.local/bin/bitwuzla")"
check_pinned_binary "bitwuzla" "bitwuzla" "$BITWUZLA_BIN_DOCTOR" "$([ -x "$BITWUZLA_BIN_DOCTOR" ] && "$BITWUZLA_BIN_DOCTOR" --version 2>/dev/null | head -n 1 || true)"
Z3_BIN_DOCTOR="$(command -v z3 2>/dev/null || true)"; [ -x "$Z3_BIN_DOCTOR" ] || Z3_BIN_DOCTOR="$HOME/.local/bin/z3"
check_pinned_binary "z3" "z3" "$Z3_BIN_DOCTOR" "$([ -x "$Z3_BIN_DOCTOR" ] && "$Z3_BIN_DOCTOR" --version 2>/dev/null | head -n 1 || true)"
CVC5_BIN_DOCTOR="$(command -v cvc5 2>/dev/null || true)"; [ -x "$CVC5_BIN_DOCTOR" ] || CVC5_BIN_DOCTOR="$HOME/.local/bin/cvc5"
check_pinned_binary "cvc5" "cvc5" "$CVC5_BIN_DOCTOR" "$([ -x "$CVC5_BIN_DOCTOR" ] && "$CVC5_BIN_DOCTOR" --version 2>/dev/null | head -n 1 || true)"
for spec in "jasminc jasmin" "jasmin-ct jasmin" "jasmin-checksafety jasmin" "easycrypt easycrypt" "binsec binsec"; do
  set -- $spec
  JB="$(command -v "$1" 2>/dev/null || true)"
  JPIN="$(read_lock_val "$2" version)"
  if [ -n "$JB" ]; then
    # Each tool reports its version with a different flag: jasmin-ct and
    # jasmin-checksafety take --version, jasminc and binsec take -version, and
    # EasyCrypt has neither and prints "git-hash: <version>" to stderr under
    # "easycrypt config".
    JOUT=""; JVER=""
    if [ "$1" = "easycrypt" ]; then
      JOUT="$("$1" config 2>&1 </dev/null | grep -E '^git-hash:' | head -n 1 || true)"
      JVER="$(printf '%s' "$JOUT" | sed -n 's/^git-hash:[[:space:]]*\([0-9][0-9]*\.[0-9][0-9]*\(\.[0-9][0-9]*\)\{0,1\}\)[[:space:]]*$/\1/p' | head -n 1 || true)"
    else
      for JFLAG in --version -version; do
        JOUT="$("$1" "$JFLAG" 2>/dev/null </dev/null | head -n 1 || true)"
        JVER="$(printf '%s' "$JOUT" | grep -Eo '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n 1 || true)"
        [ -n "$JVER" ] && break
      done
    fi
    if [ -z "$JVER" ]; then record_check 2 "$1" "optional" "warn" "$JOUT" "$JB" "$JPIN" "" "Present but its version could not be measured against toolchain.lock [$2] (NEEDS-RUN)"
    elif [ "$JVER" != "$JPIN" ]; then record_check 2 "$1" "optional" "warn" "$JVER" "$JB" "$JPIN" "" "$1 $JVER differs from toolchain.lock [$2] pin $JPIN"
    else record_check 2 "$1" "optional" "ok" "$JVER" "$JB" "$JPIN" "" "$1 matches toolchain.lock [$2] version"; fi
  else record_check 2 "$1" "optional" "warn" "" "" "$JPIN" "" "Not installed on this host; lock pin exists, binary check is NEEDS-RUN here"; fi
done
PIN_WHY3="$(read_lock_val verification why3)"
WHY3_META="$HOME/.moon/lib/why3/META"
if [ -f "$WHY3_META" ] && grep -Fq "version = \"$PIN_WHY3\"" "$WHY3_META" 2>/dev/null; then
  record_check 2 "why3" "required" "ok" "$PIN_WHY3" "$WHY3_META" "$PIN_WHY3" "" "Bundled Why3 META matches toolchain.lock"
else
  record_check 2 "why3" "required" "warn" "" "$WHY3_META" "$PIN_WHY3" "" "Bundled Why3 META does not confirm lock why3 $PIN_WHY3 (NEEDS-RUN)"
fi
PIN_CHROMIUM="$(read_lock_val chromium chromium_version)"
CHROMIUM_RT="$ROOT/$(read_lock_val chromium runtime_lock)"
json_str_field() { # file key -> first string value or ""
  [ -f "$1" ] || return 0
  grep -o "\"$2\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" "$1" 2>/dev/null | head -n 1 | sed 's/^[^:]*:[[:space:]]*"//; s/"$//' || true
}
if [ ! -f "$CHROMIUM_RT" ]; then
  record_check 2 "chromium" "required" "warn" "" "" "$PIN_CHROMIUM" "" "Chromium runtime lock file missing ($CHROMIUM_RT); chromium check is NEEDS-RUN (unmeasured)"
else
  CH_MISMATCH=""; CH_UNMEASURED=""
  ch_cmp() { # lock_key runtime_key label
    local lv rv
    lv="$(read_lock_val chromium "$1")"; rv="$(json_str_field "$CHROMIUM_RT" "$2")"
    if [ -z "$lv" ] || [ -z "$rv" ]; then CH_UNMEASURED="${CH_UNMEASURED:+$CH_UNMEASURED, }$3 (lock='${lv:-missing}' runtime='${rv:-missing}')"
    elif [ "$lv" != "$rv" ]; then CH_MISMATCH="${CH_MISMATCH:+$CH_MISMATCH, }$3 lock=$lv runtime=$rv"; fi
  }
  ch_cmp playwright_package_version playwrightPackageVersion playwright
  ch_cmp playwright_build_revision playwrightBuildRevision playwright-build
  ch_cmp chromium_version chromiumVersion chromium
  ch_cmp chromium_product chromiumProduct chromium-product
  ch_cmp chromium_revision chromiumRevision chromium-revision
  ch_cmp chromium_v8_version chromiumV8Version v8
  ch_cmp executable_sha256_linux_aarch64 executableSha256 executable-sha256-aarch64
  CH_SHA_X64="$(read_lock_val chromium executable_sha256_linux_x86_64)"
  [ "$CH_SHA_X64" = "NEEDS-RUN" ] && CH_UNMEASURED="${CH_UNMEASURED:+$CH_UNMEASURED, }executable_sha256_linux_x86_64=NEEDS-RUN (unmeasured)"
  if [ -n "$CH_MISMATCH" ]; then
    LOCK_DRIFT_FAIL=1
    record_check 2 "chromium" "required" "fail" "$PIN_CHROMIUM" "$CHROMIUM_RT" "$PIN_CHROMIUM" "Align toolchain.lock [chromium] with $(read_lock_val chromium runtime_lock)" "Chromium lock values differ from the runtime lock: $CH_MISMATCH"
  elif [ -n "$CH_UNMEASURED" ]; then
    record_check 2 "chromium" "required" "warn" "$PIN_CHROMIUM" "$CHROMIUM_RT" "$PIN_CHROMIUM" "" "Chromium measured fields match the runtime lock; unmeasured fields: $CH_UNMEASURED (NEEDS-RUN)"
  else
    record_check 2 "chromium" "required" "ok" "$PIN_CHROMIUM" "$CHROMIUM_RT" "$PIN_CHROMIUM" "" "Chromium lock values match the runtime lock (playwright $(read_lock_val chromium playwright_package_version), chromium $PIN_CHROMIUM)"
  fi
fi
CI_KEYS="actions_checkout actions_setup_node actions_cache actions_upload_artifact actions_upload_pages_artifact actions_configure_pages actions_deploy_pages"
CI_MISSING=""; CI_INVALID=""; CI_UNLOCKED=""; CI_TAG_REFS=""; CI_PIN_COUNT=0; CI_TAG_COUNT=0
for k in $CI_KEYS; do
  v="$(read_lock_val ci-actions "$k")"
  if [ -z "$v" ]; then CI_MISSING="${CI_MISSING:+$CI_MISSING, }$k"
  elif printf '%s' "$v" | grep -Eq '^[0-9a-f]{40}$'; then CI_PIN_COUNT=$((CI_PIN_COUNT + 1))
  else CI_INVALID="${CI_INVALID:+$CI_INVALID, }$k='$v'"; fi
  tv="$(read_lock_val ci-actions "${k}_tag")"
  if [ -z "$tv" ]; then CI_MISSING="${CI_MISSING:+$CI_MISSING, }${k}_tag"
  elif printf '%s' "$tv" | grep -Eq '^v[0-9]+(\.[0-9]+)*$'; then CI_TAG_COUNT=$((CI_TAG_COUNT + 1))
  else CI_INVALID="${CI_INVALID:+$CI_INVALID, }${k}_tag='$tv'"; fi
done
WF_DIR="$ROOT/.github/workflows"
CI_MISMATCH=""
if [ -d "$WF_DIR" ]; then
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    u="${line##*uses:}"; u="$(printf '%s' "$u" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    ctag=""; case "$u" in *"#"*) ctag="$(printf '%s' "${u##*#}" | tr -d '[:space:]')"; u="$(printf '%s' "${u%%#*}" | sed 's/[[:space:]]*$//')" ;; esac
    act="${u%%@*}"; ref="${u##*@}"; key="actions_$(printf '%s' "${act#actions/}" | tr '-' '_')"
    case " $CI_KEYS " in *" $key "*) ;; *) CI_UNLOCKED="${CI_UNLOCKED:+$CI_UNLOCKED, }$act" ;; esac
    lockv="$(read_lock_val ci-actions "$key")"; locktag="$(read_lock_val ci-actions "${key}_tag")"
    if printf '%s' "$ref" | grep -Eq '^[0-9a-f]{40}$'; then
      if [ -n "$lockv" ] && [ "$ref" != "$lockv" ]; then CI_MISMATCH="${CI_MISMATCH:+$CI_MISMATCH, }$act@$ref lock=$lockv"; fi
      if [ -n "$ctag" ] && [ -n "$locktag" ] && [ "$ctag" != "$locktag" ]; then CI_MISMATCH="${CI_MISMATCH:+$CI_MISMATCH, }$act@$ref#$ctag lock-tag=$locktag"; fi
    elif [ -n "$locktag" ] && [ "$ref" != "$locktag" ]; then
      CI_MISMATCH="${CI_MISMATCH:+$CI_MISMATCH, }$act@$ref lock-tag=$locktag"
    else CI_TAG_REFS="${CI_TAG_REFS:+$CI_TAG_REFS, }$act@$ref"; fi
  done <<EOF
$(grep -rhE 'uses:[[:space:]]*actions/[a-z0-9-]+@' "$WF_DIR" 2>/dev/null | sort -u || true)
EOF
fi
CI_PROBLEM="${CI_MISSING:+missing: $CI_MISSING }${CI_INVALID:+invalid: $CI_INVALID }${CI_UNLOCKED:+used but not locked: $CI_UNLOCKED }${CI_MISMATCH:+mismatch: $CI_MISMATCH}"
if [ -n "$CI_PROBLEM" ]; then
  LOCK_DRIFT_FAIL=1
  record_check 2 "ci-actions" "required" "fail" "$CI_PIN_COUNT valid pins, $CI_TAG_COUNT tags" "$LOCK_FILE" "7 tag+commit pins" "Pin every CI action by tag and full commit SHA in toolchain.lock [ci-actions] and in .github/workflows" "CI action pin problem: $CI_PROBLEM"
elif [ ! -d "$WF_DIR" ]; then
  record_check 2 "ci-actions" "required" "warn" "$CI_PIN_COUNT valid pins, $CI_TAG_COUNT tags" "$LOCK_FILE" "7 tag+commit pins" "" "All $CI_PIN_COUNT [ci-actions] lock pins are valid commit SHAs with $CI_TAG_COUNT tags; workflow usage is NEEDS-RUN (no .github/workflows here, unmeasured)"
elif [ -n "$CI_TAG_REFS" ]; then
  record_check 2 "ci-actions" "required" "warn" "$CI_PIN_COUNT valid pins, $CI_TAG_COUNT tags" "$LOCK_FILE" "7 tag+commit pins" "" "Lock tag+commit pins are valid and workflow tags match lock tags; the commit behind a tag-only workflow ref cannot be compared offline, so tag-to-commit equivalence is NEEDS-RUN (unmeasured) for: $CI_TAG_REFS"
else
  record_check 2 "ci-actions" "required" "ok" "$CI_PIN_COUNT valid pins, $CI_TAG_COUNT tags" "$LOCK_FILE" "7 tag+commit pins" "" "Every CI action is pinned by commit in toolchain.lock and matches workflow usage (commit and tag)"
fi

# Clang pin (R10 entry, checked in doctor per NAMED FIX R1-01): [clang] must
# agree with [platform] clang, and the clang binary must match by version+sha.
CLANG_PIN_VER="$(read_lock_val clang version)"
CLANG_PLATFORM_VER="$(read_lock_val platform clang)"
CLANG_PIN_SHA="$(read_lock_val clang "binary_sha256_${HOST_LOCK_ARCH}")"
CLANG_ARCHIVE_SHA="$(read_lock_val clang archive_sha256_linux_x86_64)"
CLANG_BIN_DOCTOR="$(command -v clang 2>/dev/null || true)"; [ -n "$CLANG_BIN_DOCTOR" ] && [ -x "$CLANG_BIN_DOCTOR" ] || CLANG_BIN_DOCTOR="$HOME/.local/bin/clang"
if [ -z "$CLANG_PIN_VER" ]; then
  LOCK_DRIFT_FAIL=1
  record_check 2 "clang" "required" "fail" "" "$LOCK_FILE" "clang [clang] version" "Add the [clang] section from R10 to toolchain.lock" "toolchain.lock has no [clang] version; clang check fails"
elif [ -n "$CLANG_PLATFORM_VER" ] && [ "$CLANG_PIN_VER" != "$CLANG_PLATFORM_VER" ]; then
  LOCK_DRIFT_FAIL=1
  record_check 2 "clang" "required" "fail" "$CLANG_PIN_VER" "$LOCK_FILE" "$CLANG_PLATFORM_VER" "Align [clang] version with [platform] clang in toolchain.lock" "[clang] version $CLANG_PIN_VER differs from [platform] clang $CLANG_PLATFORM_VER"
elif ! printf '%s' "$CLANG_ARCHIVE_SHA" | grep -Eq '^[0-9a-f]{64}$'; then
  LOCK_DRIFT_FAIL=1
  record_check 2 "clang" "required" "fail" "$CLANG_PIN_VER" "$LOCK_FILE" "$CLANG_PIN_VER" "Set [clang] archive_sha256_linux_x86_64 to the LLVM release sha256" "[clang] archive_sha256_linux_x86_64 is not a 64-hex sha256: '$CLANG_ARCHIVE_SHA'"
elif [ -n "$CLANG_BIN_DOCTOR" ] && [ -x "$CLANG_BIN_DOCTOR" ]; then
  CLANG_OUT="$("$CLANG_BIN_DOCTOR" --version 2>/dev/null | head -n 1 || true)"
  CLANG_ACTUAL_VER="$(printf '%s' "$CLANG_OUT" | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
  CLANG_ACTUAL_SHA="$(compute_sha256 "$CLANG_BIN_DOCTOR")"
  if [ "$CLANG_ACTUAL_VER" != "$CLANG_PIN_VER" ]; then
    LOCK_DRIFT_FAIL=1
    record_check 2 "clang" "required" "fail" "${CLANG_ACTUAL_VER:-$CLANG_OUT}" "$CLANG_BIN_DOCTOR" "$CLANG_PIN_VER sha256:$CLANG_PIN_SHA" "Install clang $CLANG_PIN_VER (see docs/TOOLCHAIN-FACTS.md)" "clang $CLANG_ACTUAL_VER differs from lock [clang] $CLANG_PIN_VER at $CLANG_BIN_DOCTOR"
  elif [ "$CLANG_PIN_SHA" = "NEEDS-RUN" ]; then
    record_check 2 "clang" "required" "warn" "$CLANG_ACTUAL_VER" "$CLANG_BIN_DOCTOR" "$CLANG_PIN_VER sha256:$CLANG_PIN_SHA" "" "clang version matches lock; binary sha256 for $HOST_LOCK_ARCH is NEEDS-RUN (unmeasured)"
  elif [ "$CLANG_ACTUAL_SHA" != "$CLANG_PIN_SHA" ]; then
    LOCK_DRIFT_FAIL=1
    record_check 2 "clang" "required" "fail" "$CLANG_ACTUAL_VER" "$CLANG_BIN_DOCTOR" "$CLANG_PIN_VER sha256:$CLANG_PIN_SHA" "Install clang $CLANG_PIN_VER (see docs/TOOLCHAIN-FACTS.md)" "clang sha256 $CLANG_ACTUAL_SHA differs from lock $CLANG_PIN_SHA at $CLANG_BIN_DOCTOR"
  else
    record_check 2 "clang" "required" "ok" "$CLANG_ACTUAL_VER" "$CLANG_BIN_DOCTOR" "$CLANG_PIN_VER sha256:$CLANG_PIN_SHA" "" "clang matches lock [clang] version and sha256 ($HOST_LOCK_ARCH); archive sha256 is lock-checked as format only (archive not present, NEEDS-RUN for aarch64 binary)"
  fi
else
  record_check 2 "clang" "required" "warn" "" "${CLANG_BIN_DOCTOR:-}" "$CLANG_PIN_VER sha256:$CLANG_PIN_SHA" "" "clang binary not found; lock [clang] pin exists, binary check is NEEDS-RUN here"
fi

# Lean resolution (F1b). The proofs build with the Lean that spec/ resolves (elan reads
# spec/lean-toolchain); tools that call lean outside spec/ get whatever the caller's
# original PATH resolves. Ambient LEAN_PATH is cleared for both probes.
parse_lean_version() {
  sed -n 's/.*version \([0-9][0-9.]*\).*/\1/p' | head -n 1
}
LEAN_BIN="$(command -v lean 2>/dev/null || true)"
LEAN_DIR="$ROOT"
[ -f "$ROOT/spec/lean-toolchain" ] && LEAN_DIR="$ROOT/spec"
LEAN_VER=""
if [ -n "$LEAN_BIN" ]; then
  LEAN_VER="$( (cd "$LEAN_DIR" && env -u LEAN_PATH lean --version) 2>/dev/null | parse_lean_version || true)"
fi
ORIG_LEAN_BIN="$(PATH="$ORIG_PATH"; command -v lean 2>/dev/null || true)"
ORIG_LEAN_VER=""
if [ -n "$ORIG_LEAN_BIN" ]; then
  ORIG_LEAN_VER="$( (cd "$ROOT" && PATH="$ORIG_PATH" && export PATH && env -u LEAN_PATH lean --version) 2>/dev/null | parse_lean_version || true)"
fi

QUINT_BIN="$(command -v quint 2>/dev/null || true)"
if [ -n "$QUINT_BIN" ]; then
  QUINT_VER="$(quint --version 2>/dev/null | head -n 1 || true)"
  if [ -n "$QUINT_VER" ] && ver_ge "$QUINT_VER" "0.35"; then
    if [ -n "$PIN_QUINT" ] && [ "$QUINT_VER" != "$PIN_QUINT" ] && [ "$STRICT_TIER" -ge 2 ]; then
      record_check 2 "quint" "required" "fail" "$QUINT_VER" "$QUINT_BIN" "$PIN_QUINT" \
        "npm install -g @informalsystems/quint@$PIN_QUINT" \
        "Quint $QUINT_VER mismatches toolchain.lock pin ($PIN_QUINT) under --strict-tier $STRICT_TIER"
    else
      record_check 2 "quint" "required" "ok" "$QUINT_VER" "$QUINT_BIN" "$PIN_QUINT" "" "Supports --backend veil and --proofs"
    fi
  else
    record_check 2 "quint" "required" "fail" "$QUINT_VER" "$QUINT_BIN" "$PIN_QUINT" \
      'npm install -g @informalsystems/quint@0.35.0' \
      "Quint >= 0.35.0 required for Veil 2.0 / Lean 4 proof backend"
  fi
else
  record_check 2 "quint" "required" "missing" "" "" "$PIN_QUINT" \
    'npm install -g @informalsystems/quint@0.35.0' \
    "Quint CLI not found"
fi

# quint-veil (F1a): ready only when the spec/ Lake workspace exists and its formal
# bootstrap receipt (written by ./bin/selune spec-build) shows a passed Veil import for
# the current Lean version, lean-toolchain and lake-manifest.json.
SPEC_WS="$ROOT/spec"
SPEC_LAKE_DIR="$SPEC_WS/.lake"
BOOT_RECEIPT="$SPEC_LAKE_DIR/selune-formal-bootstrap.json"
# Read one string field from the (already validated) single-object receipt; "" otherwise.
read_receipt_str() {
  jq -r --arg k "$2" '(.[$k] | strings) // ""' "$1" 2>/dev/null || true
}
is_sha256_hex() {
  [ ${#1} -eq 64 ] && case "$1" in *[!0-9a-f]*) return 1 ;; *) return 0 ;; esac
}
VEIL_PIN_LABEL="veil 2.0 ($PIN_VEIL_REV)"
if [ -z "$QUINT_BIN" ]; then
  record_check 2 "quint-veil" "required" "missing" "" "$SPEC_WS" "$VEIL_PIN_LABEL" \
    'npm install -g @informalsystems/quint@0.35.0 && quint veil install && ./bin/selune spec-build' \
    "Requires Quint >= 0.35.0 (workspace $SPEC_WS)"
else
  VEIL_OUT="$(quint veil status 2>&1 || true)"
  VEIL_WS=""
  if printf '%s' "$VEIL_OUT" | grep -q "^ready "; then
    VEIL_WS="$(printf '%s' "$VEIL_OUT" | awk '{print $2}' | head -n 1)"
  fi
  BOOT_PROBLEM=""
  BOOT_BUILT=""
  if [ -z "$VEIL_WS" ]; then
    BOOT_PROBLEM="quint veil workspace not initialized (run quint veil install)"
  elif [ ! -d "$SPEC_LAKE_DIR" ]; then
    BOOT_PROBLEM="spec/.lake not built"
  elif [ ! -f "$BOOT_RECEIPT" ]; then
    BOOT_PROBLEM="no formal bootstrap receipt at $BOOT_RECEIPT"
  elif ! command -v jq >/dev/null 2>&1; then
    BOOT_PROBLEM="jq is needed to read the bootstrap receipt"
  elif ! jq -s -e 'length == 1 and (.[0] | type == "object")' "$BOOT_RECEIPT" >/dev/null 2>&1; then
    BOOT_PROBLEM="bootstrap receipt is not one JSON object"
  else
    BOOT_SCHEMA="$(read_receipt_str "$BOOT_RECEIPT" schema)"
    BOOT_LEAN="$(read_receipt_str "$BOOT_RECEIPT" lean_version)"
    BOOT_TC="$(read_receipt_str "$BOOT_RECEIPT" lean_toolchain_sha256)"
    BOOT_MANIFEST="$(read_receipt_str "$BOOT_RECEIPT" lake_manifest_sha256)"
    BOOT_VEIL="$(read_receipt_str "$BOOT_RECEIPT" veil_import)"
    BOOT_BUILT="$(read_receipt_str "$BOOT_RECEIPT" built_at_utc)"
    BOOT_OLEAN_REL="$(read_receipt_str "$BOOT_RECEIPT" veil_olean)"
    BOOT_OLEAN_SHA="$(read_receipt_str "$BOOT_RECEIPT" veil_olean_sha256)"
    # Schema /1 receipts carry no artifact field; the smoke's Lake layout puts Veil here.
    [ -n "$BOOT_OLEAN_REL" ] || BOOT_OLEAN_REL=".lake/packages/veil/.lake/build/lib/lean/Veil.olean"
    BOOT_OLEAN="$SPEC_WS/$BOOT_OLEAN_REL"
    CUR_TC="$( [ -f "$SPEC_WS/lean-toolchain" ] && compute_sha256 "$SPEC_WS/lean-toolchain" || true)"
    CUR_MANIFEST="$( [ -f "$SPEC_WS/lake-manifest.json" ] && compute_sha256 "$SPEC_WS/lake-manifest.json" || true)"
    if [ "$BOOT_SCHEMA" != "selune-formal-bootstrap/1" ] && [ "$BOOT_SCHEMA" != "selune-formal-bootstrap/2" ]; then
      BOOT_PROBLEM="bootstrap receipt schema is '${BOOT_SCHEMA:-unreadable}'"
    elif [ "$BOOT_VEIL" != "passed" ]; then
      BOOT_PROBLEM="bootstrap receipt records veil_import=${BOOT_VEIL:-unknown}"
    elif [ -z "$LEAN_VER" ] || [ "$BOOT_LEAN" != "$LEAN_VER" ]; then
      BOOT_PROBLEM="bootstrap receipt Lean ${BOOT_LEAN:-unknown} differs from the Lean spec/ resolves (${LEAN_VER:-unknown})"
    elif ! is_sha256_hex "$BOOT_TC" || ! is_sha256_hex "$CUR_TC"; then
      BOOT_PROBLEM="lean-toolchain digest missing or not SHA-256 (receipt or spec/lean-toolchain)"
    elif ! is_sha256_hex "$BOOT_MANIFEST" || ! is_sha256_hex "$CUR_MANIFEST"; then
      BOOT_PROBLEM="lake-manifest digest missing or not SHA-256 (receipt or spec/lake-manifest.json)"
    elif [ "$BOOT_TC" != "$CUR_TC" ]; then
      BOOT_PROBLEM="spec/lean-toolchain changed since the bootstrap receipt"
    elif [ "$BOOT_MANIFEST" != "$CUR_MANIFEST" ]; then
      BOOT_PROBLEM="spec/lake-manifest.json changed since the bootstrap receipt"
    else
      # The artifact must be exactly the smoke's Veil.olean, physically inside spec/.lake
      # (no other path, no symlink out of the workspace), before its digest is compared.
      VEIL_OLEAN_EXPECTED=".lake/packages/veil/.lake/build/lib/lean/Veil.olean"
      SPEC_LAKE_REAL="$(cd -P "$SPEC_LAKE_DIR" 2>/dev/null && pwd -P || true)"
      BOOT_OLEAN_DIR_REAL="$(cd -P "$(dirname "$BOOT_OLEAN")" 2>/dev/null && pwd -P || true)"
      if [ "$BOOT_OLEAN_REL" != "$VEIL_OLEAN_EXPECTED" ]; then
        BOOT_PROBLEM="bootstrap receipt veil_olean is not $VEIL_OLEAN_EXPECTED"
      elif [ ! -f "$BOOT_OLEAN" ]; then
        BOOT_PROBLEM="Veil artifact used by the smoke is gone ($BOOT_OLEAN)"
      elif [ -L "$BOOT_OLEAN" ] || [ -L "$SPEC_LAKE_DIR" ] || [ -z "$SPEC_LAKE_REAL" ] \
        || [ "$BOOT_OLEAN_DIR_REAL" != "$SPEC_LAKE_REAL/packages/veil/.lake/build/lib/lean" ]; then
        BOOT_PROBLEM="Veil artifact resolves outside spec/.lake ($BOOT_OLEAN_DIR_REAL)"
      elif [ "$BOOT_SCHEMA" = "selune-formal-bootstrap/2" ] \
        && { ! is_sha256_hex "$BOOT_OLEAN_SHA" || [ "$(compute_sha256 "$BOOT_OLEAN")" != "$BOOT_OLEAN_SHA" ]; }; then
        BOOT_PROBLEM="Veil artifact changed since the bootstrap receipt ($BOOT_OLEAN)"
      fi
    fi
  fi
  if [ -z "$BOOT_PROBLEM" ]; then
    record_check 2 "quint-veil" "required" "ok" "bootstrap $BOOT_BUILT" "$SPEC_WS" "$VEIL_PIN_LABEL" "" \
      "Veil import passed in workspace $SPEC_WS (receipt matches Lean $LEAN_VER and lake-manifest; quint veil: $VEIL_WS)"
  elif [ -z "$VEIL_WS" ]; then
    record_check 2 "quint-veil" "required" "missing" "" "$SPEC_WS" "$VEIL_PIN_LABEL" \
      'quint veil install && ./bin/selune spec-build' \
      "missing: $BOOT_PROBLEM; then run ./bin/selune spec-build (workspace $SPEC_WS)"
  else
    record_check 2 "quint-veil" "required" "missing" "" "$SPEC_WS" "$VEIL_PIN_LABEL" \
      './bin/selune spec-build' \
      "missing: run ./bin/selune spec-build ($BOOT_PROBLEM; workspace $SPEC_WS)"
  fi
fi

if [ -n "$LEAN_BIN" ]; then
  if [ -z "$LEAN_VER" ]; then
    LEAN_ST="warn"
    [ "$STRICT_TIER" -ge 2 ] && LEAN_ST="fail"
    record_check 2 "lean" "required" "$LEAN_ST" "unknown" "$LEAN_BIN" "$PIN_LEAN" \
      "(cd spec && lean --version)  # then: elan toolchain install leanprover/lean4:v$PIN_LEAN" \
      "Could not read a Lean version from $LEAN_DIR (lean --version gave no parsable version)"
  elif [ -n "$PIN_LEAN" ] && [ "$LEAN_VER" != "$PIN_LEAN" ] && [ "$STRICT_TIER" -lt 2 ]; then
    record_check 2 "lean" "required" "warn" "$LEAN_VER" "$LEAN_BIN" "$PIN_LEAN" \
      "elan toolchain install leanprover/lean4:v$PIN_LEAN" \
      "Lean $LEAN_VER (from $LEAN_DIR) differs from toolchain.lock pin ($PIN_LEAN)"
  elif [ -n "$PIN_LEAN" ] && [ "$LEAN_VER" != "$PIN_LEAN" ]; then
    record_check 2 "lean" "required" "fail" "$LEAN_VER" "$LEAN_BIN" "$PIN_LEAN" \
      "elan toolchain install leanprover/lean4:v$PIN_LEAN" \
      "Lean $LEAN_VER (from $LEAN_DIR) mismatches toolchain.lock pin ($PIN_LEAN) under --strict-tier $STRICT_TIER"
  else
    record_check 2 "lean" "required" "ok" "$LEAN_VER" "$LEAN_BIN" "$PIN_LEAN" "" "Lean 4 kernel for ProofAudit and Veil proofs (resolved from $LEAN_DIR)"
  fi
else
  record_check 2 "lean" "required" "missing" "" "" "$PIN_LEAN" \
    "curl -sSf https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh | sh && elan default leanprover/lean4:v$PIN_LEAN" \
    "Lean 4 not found (required for Veil/Lean kernel proof audit)"
fi

# Lean pin values and the carried quint-lean patch (U2 pin, Lean 4.36.0).
# The lock must name the 4.36.0 commit, spec/lean-toolchain must resolve to the
# same version, the veil revision in the lock must match spec/lake-manifest.json,
# and the carried patch must hash to its pinned digest.
LEAN_TC_FILE="$ROOT/spec/lean-toolchain"
LEAN_MANIFEST="$ROOT/spec/lake-manifest.json"
QUINT_PATCH="$ROOT/spec/patches/quint-lean-lean436.patch"
QUINT_PATCH_WANT="be67b8f4dbefed86532e50c2dd4f675713829d179275efc31adb24136637b56d"
PIN_PROBLEM=""
if [ -z "$PIN_LEAN_COMMIT" ]; then
  PIN_PROBLEM="toolchain.lock has no verification lean_commit"
elif [ -n "$LEAN_BIN" ] && [ -n "$LEAN_VER" ]; then
  LEAN_FULL="$( (cd "$LEAN_DIR" && env -u LEAN_PATH lean --version) 2>/dev/null | head -n 1 || true)"
  case "$LEAN_FULL" in
    *"$PIN_LEAN_COMMIT"*) : ;;
    *) PIN_PROBLEM="lean --version does not name lock lean_commit $PIN_LEAN_COMMIT ($LEAN_FULL)" ;;
  esac
fi
if [ -z "$PIN_PROBLEM" ] && [ -f "$LEAN_TC_FILE" ]; then
  TC_TEXT="$(cat "$LEAN_TC_FILE")"
  [ "$TC_TEXT" = "leanprover/lean4:v$PIN_LEAN" ] || PIN_PROBLEM="spec/lean-toolchain is '$TC_TEXT', expected leanprover/lean4:v$PIN_LEAN"
fi
if [ -z "$PIN_PROBLEM" ] && [ -f "$LEAN_MANIFEST" ] && command -v jq >/dev/null 2>&1; then
  MANIFEST_VEIL="$(jq -r '.packages[] | select(.name=="veil") | .rev' "$LEAN_MANIFEST" 2>/dev/null | head -n 1 || true)"
  [ "$MANIFEST_VEIL" = "$PIN_VEIL_REV" ] || PIN_PROBLEM="spec/lake-manifest.json veil rev ${MANIFEST_VEIL:-missing} differs from lock veil_rev $PIN_VEIL_REV"
fi
if [ -z "$PIN_PROBLEM" ]; then
  if [ ! -f "$QUINT_PATCH" ]; then
    PIN_PROBLEM="carried patch missing: $QUINT_PATCH"
  else
    PATCH_GOT="$(compute_sha256 "$QUINT_PATCH")"
    [ "$PATCH_GOT" = "$QUINT_PATCH_WANT" ] || PIN_PROBLEM="patch sha256 is $PATCH_GOT, expected $QUINT_PATCH_WANT"
  fi
fi
if [ -z "$PIN_PROBLEM" ]; then
  record_check 2 "lean-pin" "required" "ok" "lean $PIN_LEAN ($PIN_LEAN_COMMIT)" "$QUINT_PATCH" "sha256:$QUINT_PATCH_WANT" "" "Lock lean/lean_commit/veil_rev, spec/lean-toolchain, lake-manifest veil rev and patch digest all match the 4.36.0 pin"
else
  LEANPIN_ST="warn"
  [ "$STRICT_TIER" -ge 2 ] && LEANPIN_ST="fail"
  record_check 2 "lean-pin" "required" "$LEANPIN_ST" "$PIN_PROBLEM" "$QUINT_PATCH" "sha256:$QUINT_PATCH_WANT" "Align toolchain.lock, spec/lean-toolchain and spec/lake-manifest.json with the pinned Lean and restore spec/patches/quint-lean-lean436.patch" "Lean pin check failed: $PIN_PROBLEM"
fi

# Lean on the caller's own PATH (before the doctor prepends ~/.elan/bin), from the repo root.
# Optional: it does not change tier readiness, but tools run outside spec/ use this Lean.
if [ -z "$ORIG_LEAN_BIN" ]; then
  record_check 2 "lean-on-path" "optional" "warn" "" "" "$PIN_LEAN" \
    'export PATH=$HOME/.elan/bin:$PATH' \
    "lean is not on your shell PATH; spec/ resolves ${LEAN_VER:-unknown} via ${LEAN_BIN:-nothing}"
elif [ -z "$ORIG_LEAN_VER" ]; then
  record_check 2 "lean-on-path" "optional" "warn" "unknown" "$ORIG_LEAN_BIN" "$PIN_LEAN" "" \
    "Could not read a Lean version from $ORIG_LEAN_BIN at the repo root; spec/ resolves ${LEAN_VER:-unknown}"
elif [ -n "$PIN_LEAN" ] && [ "$ORIG_LEAN_VER" != "$PIN_LEAN" ]; then
  record_check 2 "lean-on-path" "optional" "warn" "$ORIG_LEAN_VER" "$ORIG_LEAN_BIN" "$PIN_LEAN" \
    "elan default leanprover/lean4:v$PIN_LEAN" \
    "lean on your PATH at the repo root is $ORIG_LEAN_VER, not the pin $PIN_LEAN (spec/ resolves ${LEAN_VER:-unknown}); tools run outside spec/ get $ORIG_LEAN_VER"
else
  record_check 2 "lean-on-path" "optional" "ok" "$ORIG_LEAN_VER" "$ORIG_LEAN_BIN" "$PIN_LEAN" "" \
    "lean on your PATH at the repo root matches the pin (spec/ resolves ${LEAN_VER:-unknown})"
fi

DRWATT_BIN="$(command -v drwatt 2>/dev/null || true)"
if [ -n "$DRWATT_BIN" ]; then
  DRWATT_VER="$(drwatt version 2>/dev/null | head -n 1 || echo installed)"
  record_check 2 "drwatt" "optional" "ok" "$DRWATT_VER" "$DRWATT_BIN" "optional" "" "EARS / requirements.json governance CLI"
else
  record_check 2 "drwatt" "optional" "warn" "" "" "optional" \
    'Optional: install drwatt for live requirements.json validation (MARS 1.0 & OpenSpec still run standalone)' \
    "Optional spec-governance CLI not installed"
fi

GRAPHIFY_BIN="$(command -v graphify 2>/dev/null || true)"
if [ -n "$GRAPHIFY_BIN" ]; then
  GRAPHIFY_VER="$(graphify --version 2>/dev/null | tail -n 1 | awk '{print $NF}' || true)"
  record_check 2 "graphify" "optional" "ok" "$GRAPHIFY_VER" "$GRAPHIFY_BIN" "$PIN_GRAPHIFY" "" "Optional non-code knowledge layer (off commit path)"
else
  record_check 2 "graphify" "optional" "warn" "" "" "$PIN_GRAPHIFY" \
    'Optional: uv tool install graphifyy==0.9.121 (off commit critical path)' \
    "Optional knowledge-layer tool not installed"
fi

# Non-blocking optional llm-wiki/ compiled knowledge base & SIM health check (pure MoonBit wiki-tool)
WIKI_ROOT="$ROOT/llm-wiki"
WIKI_TOOL="$WIKI_ROOT/tools/wiki-tool"
if [ -d "$WIKI_ROOT" ] && [ -x "$WIKI_TOOL" ]; then
  WIKI_RC=0
  WIKI_JSON="$("$WIKI_TOOL" lint --root "$WIKI_ROOT" --json 2>/dev/null)" || WIKI_RC=$?
  SIM_LINT_RC=0
  "$WIKI_TOOL" sim lint --root "$WIKI_ROOT" >/dev/null 2>&1 || SIM_LINT_RC=$?
  SIM_DUE_OUT="$("$WIKI_TOOL" sim observe-due --root "$WIKI_ROOT" --dry-run 2>/dev/null | head -n 1 || true)"
  WIKI_PAGES="$(find "$WIKI_ROOT/wiki/sources" "$WIKI_ROOT/wiki/entities" "$WIKI_ROOT/wiki/concepts" "$WIKI_ROOT/wiki/syntheses" -maxdepth 1 -name '*.md' 2>/dev/null | wc -l | tr -d ' ')"
  if [ "$WIKI_RC" -eq 0 ] && [ "$SIM_LINT_RC" -eq 0 ] && [ -n "$WIKI_JSON" ]; then
    record_check 2 "llm-wiki" "optional" "ok" "${WIKI_PAGES} pages" "$WIKI_ROOT" "optional" "" \
      "Optional compiled wiki & SIM memory (wiki lint + sim lint PASS; observe-due: ${SIM_DUE_OUT:-checked}, off commit path)"
  else
    record_check 2 "llm-wiki" "optional" "warn" "${WIKI_PAGES} pages" "$WIKI_ROOT" "optional" \
      "./bin/selune wiki lint && ./bin/selune wiki sim lint && ./bin/selune wiki sim observe-due" \
      "Optional llm-wiki/ lint (rc=${WIKI_RC}) or SIM memory lint (rc=${SIM_LINT_RC}) reported issues (non-blocking)"
  fi
else
  record_check 2 "llm-wiki" "optional" "warn" "" "" "optional" "" \
    "Optional llm-wiki/ compiled knowledge base not present (off commit path)"
fi

# ============================================================================
# Repository Integrity: toolchain.lock SHA-256 & tools/vendor/ pins
# ============================================================================
LOCK_STATUS="missing"
LOCK_SHA=""
LOCK_DIGEST=""
LOCK_DOCS_MATCH="false"
if [ -f "$LOCK_FILE" ]; then
  LOCK_SHA="$(compute_sha256 "$LOCK_FILE")"
  LOCK_DIGEST="tc:sha256:$LOCK_SHA"
  LOCK_STATUS="ok"
  if [ -f "$ROOT/docs/TOOLCHAIN-FACTS.md" ] && grep -Fq "$LOCK_DIGEST" "$ROOT/docs/TOOLCHAIN-FACTS.md"; then
    LOCK_DOCS_MATCH="true"
  fi
else
  add_fix "Restore toolchain.lock at $LOCK_FILE"
fi

# Bind the lock bytes to libs/toolchain/types.mbt pinned_toolchain_digest (R1-02).
# A canonical-lock mismatch fails the run; an overlay lock is reported as such.
TOOLCHAIN_DIGEST_FAIL=0
TYPES_MBT="$ROOT/libs/toolchain/types.mbt"
PIN_DIGEST=""
[ -f "$TYPES_MBT" ] && PIN_DIGEST="$(grep -o 'tc:sha256:[0-9a-f]*' "$TYPES_MBT" 2>/dev/null | head -n 1 || true)"
if [ ! -f "$LOCK_FILE" ]; then
  record_check 2 "toolchain-digest" "required" "missing" "" "$LOCK_FILE" "${PIN_DIGEST:-pinned digest}" "Restore toolchain.lock" "toolchain.lock missing; digest binding is NEEDS-RUN"
elif [ -z "$PIN_DIGEST" ]; then
  record_check 2 "toolchain-digest" "required" "warn" "$LOCK_DIGEST" "$LOCK_FILE" "tc:sha256:<sha256 of lock>" "" "No pinned_toolchain_digest found in $TYPES_MBT; digest binding is NEEDS-RUN (unmeasured)"
elif [ "$LOCK_FILE" = "$ROOT/toolchain.lock" ]; then
  if [ "$PIN_DIGEST" = "$LOCK_DIGEST" ]; then
    record_check 2 "toolchain-digest" "required" "ok" "$LOCK_DIGEST" "$TYPES_MBT" "$PIN_DIGEST" "" "pinned_toolchain_digest matches sha256 of the real toolchain.lock bytes"
  else
    TOOLCHAIN_DIGEST_FAIL=1
    record_check 2 "toolchain-digest" "required" "fail" "$LOCK_DIGEST" "$TYPES_MBT" "$PIN_DIGEST" "Set pinned_toolchain_digest in libs/toolchain/types.mbt to $LOCK_DIGEST" "pinned_toolchain_digest ($PIN_DIGEST) differs from sha256 of the real toolchain.lock bytes ($LOCK_DIGEST)"
  fi
elif [ "$PIN_DIGEST" = "$LOCK_DIGEST" ]; then
  record_check 2 "toolchain-digest" "required" "ok" "$LOCK_DIGEST" "$LOCK_FILE" "$PIN_DIGEST" "" "Overlay lock bytes are identical to the pinned lock digest"
else
  record_check 2 "toolchain-digest" "required" "warn" "$LOCK_DIGEST" "$LOCK_FILE" "$PIN_DIGEST" "" "Overlay lock ($LOCK_FILE) differs from pinned_toolchain_digest; canonical digest binding is NEEDS-RUN for this overlay (unmeasured)"
fi

VENDOR_JSON=()
VENDOR_OK_COUNT=0
VENDOR_TOTAL=3
check_vendor_repo() {
  local name="$1"
  local lock_key="$2"
  local expected_rev
  expected_rev="$(read_lock_val syntax "$lock_key")"
  local dest="$ROOT/tools/vendor/$name"
  local st="missing"
  local head_rev=""
  local detail="Run ./scripts/fetch-vendor.sh (or ./bin/selune setup-vendor)"
  if [ -d "$dest/.git" ] && command -v git >/dev/null 2>&1; then
    head_rev="$(git -C "$dest" rev-parse HEAD 2>/dev/null || true)"
    local dirty
    dirty="$(git -C "$dest" status --porcelain 2>/dev/null || true)"
    if [ -n "$dirty" ]; then
      st="warn"
      detail="Working tree has local modifications"
    elif [ -n "$expected_rev" ] && [ "$head_rev" = "$expected_rev" ]; then
      st="ok"
      detail="Clean checkout matches toolchain.lock"
      VENDOR_OK_COUNT=$((VENDOR_OK_COUNT + 1))
    else
      st="warn"
      detail="HEAD ($head_rev) differs from toolchain.lock ($expected_rev)"
    fi
  fi
  if [ "$st" != "ok" ]; then
    add_fix "./scripts/fetch-vendor.sh"
  fi
  VENDOR_JSON+=("{\"name\":\"$(json_escape "$name")\",\"status\":\"$st\",\"head\":\"$(json_escape "$head_rev")\",\"expected\":\"$(json_escape "$expected_rev")\",\"detail\":\"$(json_escape "$detail")\"}")
}

check_vendor_repo "tree-sitter-moonbit" "tree_sitter_moonbit"
check_vendor_repo "parser" "moonbit_parser"
check_vendor_repo "moonbit-agent-guide" "moonbit_agent_guide"

TIER0_READY=$([ "$TIER0_MISSING_REQ" -eq 0 ] && echo true || echo false)
TIER1_READY=$([ "$TIER0_MISSING_REQ" -eq 0 ] && [ "$TIER1_MISSING_REQ" -eq 0 ] && echo true || echo false)
TIER2_READY=$([ "$TIER0_MISSING_REQ" -eq 0 ] && [ "$TIER1_MISSING_REQ" -eq 0 ] && [ "$TIER2_MISSING_REQ" -eq 0 ] && echo true || echo false)

# One label vocabulary for headers, summary and JSON. Readiness stays cumulative; Tier 2
# whose own checks pass but whose lower tiers do not is BLOCKED (Tier 1), not optional.
TIER0_STATE=$([ "$TIER0_READY" = "true" ] && echo "READY" || echo "NEEDS SETUP")
TIER1_STATE=$([ "$TIER1_READY" = "true" ] && echo "READY" || echo "NEEDS SETUP")
if [ "$TIER2_READY" = "true" ]; then
  TIER2_STATE="READY"
elif [ "$TIER2_MISSING_REQ" -eq 0 ]; then
  TIER2_STATE="BLOCKED (Tier 1)"
else
  TIER2_STATE="NEEDS SETUP"
fi

EXIT_CODE=0
if [ "$LOCK_STATUS" != "ok" ]; then EXIT_CODE=1; fi
if [ "${TOOLCHAIN_DIGEST_FAIL:-0}" != "0" ]; then EXIT_CODE=1; fi
if [ "${LOCK_DRIFT_FAIL:-0}" != "0" ]; then EXIT_CODE=1; fi
if [ "$STRICT_TIER" -ge 0 ] && [ "$TIER0_READY" != "true" ]; then EXIT_CODE=1; fi
if [ "$STRICT_TIER" -ge 1 ] && [ "$TIER1_READY" != "true" ]; then EXIT_CODE=1; fi
if [ "$STRICT_TIER" -ge 2 ] && [ "$TIER2_READY" != "true" ]; then EXIT_CODE=1; fi

# ============================================================================
# Emit Output (--json or Human)
# ============================================================================
join_json_array() {
  local first=1
  local item
  printf '['
  for item in "$@"; do
    if [ "$first" -eq 0 ]; then printf ','; fi
    first=0
    printf '%s' "$item"
  done
  printf ']'
}

if [ "$JSON_MODE" -eq 1 ]; then
  PATH_HINTS_JSON=()
  for h in "${PATH_HINTS[@]:-}"; do
    [ -n "$h" ] && PATH_HINTS_JSON+=("\"$(json_escape "$h")\"")
  done
  FIX_JSON=()
  for f in "${FIX_COMMANDS[@]:-}"; do
    [ -n "$f" ] && FIX_JSON+=("\"$(json_escape "$f")\"")
  done
  printf '{'
  printf '"schema":"selune-doctor/1",'
  printf '"repo_root":"%s",' "$(json_escape "$ROOT")"
  printf '"platform":{"os":"%s","arch":"%s","wsl":%s,"fs":"%s"},' \
    "$(json_escape "$OS_NAME")" "$(json_escape "$ARCH_NAME")" "$IS_WSL" "$(json_escape "$FS_TYPE")"
  printf '"toolchain_lock":{"path":"%s","status":"%s","sha256":"%s","toolchain_digest":"%s","matches_docs":%s},' \
    "$(json_escape "$LOCK_FILE")" "$LOCK_STATUS" "$(json_escape "$LOCK_SHA")" "$(json_escape "$LOCK_DIGEST")" "$LOCK_DOCS_MATCH"
  printf '"vendor":{"verified":%d,"total":%d,"repos":%s},' \
    "$VENDOR_OK_COUNT" "$VENDOR_TOTAL" "$(join_json_array "${VENDOR_JSON[@]}")"
  printf '"tiers":{'
  printf '"tier0":{"label":"2-Minute Core","ready":%s,"state":"%s","missing_required":%d,"checks":%s},' \
    "$TIER0_READY" "$TIER0_STATE" "$TIER0_MISSING_REQ" "$(join_json_array "${TIER0_JSON[@]}")"
  printf '"tier1":{"label":"Local Agent Workflow","ready":%s,"state":"%s","missing_required":%d,"checks":%s},' \
    "$TIER1_READY" "$TIER1_STATE" "$TIER1_MISSING_REQ" "$(join_json_array "${TIER1_JSON[@]}")"
  printf '"tier2":{"label":"Formal Verification","ready":%s,"state":"%s","missing_required":%d,"checks":%s}' \
    "$TIER2_READY" "$TIER2_STATE" "$TIER2_MISSING_REQ" "$(join_json_array "${TIER2_JSON[@]}")"
  printf '},'
  printf '"path_hints":%s,' "$(join_json_array "${PATH_HINTS_JSON[@]:-}")"
  printf '"fix_commands":%s,' "$(join_json_array "${FIX_JSON[@]:-}")"
  printf '"strict_tier":%d,' "$STRICT_TIER"
  printf '"exit_code":%d' "$EXIT_CODE"
  printf '}\n'
  exit "$EXIT_CODE"
fi

# Human-readable output
print_badge() {
  local st="$1"
  case "$st" in
    ok)      printf '%s[OK]%s  ' "$C_GREEN" "$C_RESET" ;;
    warn)    printf '%s[WARN]%s' "$C_YELLOW" "$C_RESET" ;;
    fail)    printf '%s[FAIL]%s' "$C_RED" "$C_RESET" ;;
    missing) printf '%s[MISS]%s' "$C_RED" "$C_RESET" ;;
    skipped) printf '%s[SKIP]%s' "$C_DIM" "$C_RESET" ;;
  esac
}

print_tier_human() {
  local title="$1"
  local state_txt="$2"
  shift 2
  local state_col="$C_GREEN"
  if [ "$state_txt" != "READY" ]; then
    state_col="$C_YELLOW"
  fi
  printf '\n%s%s%s — %s%s%s\n' "$C_BOLD" "$title" "$C_RESET" "$state_col" "$state_txt" "$C_RESET"
  local item name req st ver detail
  for item in "$@"; do
    name="$(printf '%s' "$item" | sed -n 's/.*"name":"\([^"]*\)".*/\1/p')"
    st="$(printf '%s' "$item" | sed -n 's/.*"status":"\([^"]*\)".*/\1/p')"
    ver="$(printf '%s' "$item" | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')"
    detail="$(printf '%s' "$item" | sed -n 's/.*"detail":"\([^"]*\)".*/\1/p')"
    req="$(printf '%s' "$item" | sed -n 's/.*"required":\([a-z]*\).*/\1/p')"
    printf '  '
    print_badge "$st"
    printf ' %-13s ' "$name"
    if [ -n "$ver" ]; then
      printf '%-26s ' "${ver:0:26}"
    else
      printf '%-26s ' "($( [ "$req" = "true" ] && echo required || echo optional ))"
    fi
    printf '%s%s%s\n' "$C_DIM" "$detail" "$C_RESET"
  done
}

printf '%sSelûne Environment Doctor%s (%s/%s, wsl=%s, fs=%s)\n' \
  "$C_BOLD$C_CYAN" "$C_RESET" "$OS_NAME" "$ARCH_NAME" "$IS_WSL" "$FS_TYPE"
printf 'Repository : %s\n' "$ROOT"
printf 'Lock file  : %s (%s)\n' "$LOCK_DIGEST" "$LOCK_STATUS"
printf 'Container alternative    Containerfile --target tier1 or --target tier2\n'
printf 'External vendors are needed only by workflows that use those checkouts. Tier 0 does not require them.\n'
printf 'Vendors    : %d/%d verified against toolchain.lock\n' "$VENDOR_OK_COUNT" "$VENDOR_TOTAL"

print_tier_human "Tier 0: 2-Minute Core (MoonBit portable wasm-gc/js libs & starter)" "$TIER0_STATE" "${TIER0_JSON[@]}"
print_tier_human "Tier 1: Local Agent Workflow (native tests, C/libsqlite3, CLI, MCP, cells, MARS)" "$TIER1_STATE" "${TIER1_JSON[@]}"
print_tier_human "Tier 2: Formal Verification (moon prove, Quint/Veil 2.0, Lean 4, DrWatt)" "$TIER2_STATE" "${TIER2_JSON[@]}"

if [ "${#PATH_HINTS[@]}" -gt 0 ]; then
  printf '\n%sPATH notes (tools found outside your current shell PATH):%s\n' "$C_YELLOW" "$C_RESET"
  for h in "${PATH_HINTS[@]}"; do
    printf '  - %s\n' "$h"
  done
fi

if [ "${#FIX_COMMANDS[@]}" -gt 0 ]; then
  printf '\n%sActionable next steps:%s\n' "$C_BOLD" "$C_RESET"
  for f in "${FIX_COMMANDS[@]}"; do
    printf '  - %s\n' "$f"
  done
fi

printf '\nSummary: Tier 0=%s | Tier 1=%s | Tier 2=%s | Vendors=%d/%d\n' \
  "$([ "$TIER0_READY" = "true" ] && echo READY || echo MISSING)" \
  "$([ "$TIER1_READY" = "true" ] && echo READY || echo PARTIAL)" \
  "$TIER2_STATE" \
  "$VENDOR_OK_COUNT" "$VENDOR_TOTAL"

exit "$EXIT_CODE"
