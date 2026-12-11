#!/usr/bin/env bash
# Regression suite for scripts/selune-macos.sh (PR #19 audit fixes). Runs against a stub
# Apple `container` CLI, so it needs neither macOS nor a VM. Zero Python.
#
# Usage: scripts/test-selune-macos.sh
#   MACOS_SRC overrides the script under test (used to record the before-fix result).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MACOS_SRC="${MACOS_SRC:-$SCRIPT_DIR/selune-macos.sh}"

T="$(mktemp -d "${TMPDIR:-/tmp}/selune-macos-test.XXXXXX")"
trap 'rm -rf "${T:?}"' EXIT

for c in a b; do
  mkdir -p "$T/$c/scripts"
  cp "$MACOS_SRC" "$T/$c/scripts/selune-macos.sh"
  chmod +x "$T/$c/scripts/selune-macos.sh"
done
mkdir -p "$T/bin" "$T/state"
# Stub `container`: one VM, its state in $T/state (exists, running, owner), every exec logged.
cat >"$T/bin/container" <<'EOF'
#!/usr/bin/env bash
S="$STUB_STATE"
case "$1" in
  system) exit 0 ;;
  list)
    echo "ID IMAGE OS ARCH STATE ADDR"
    if [ -f "$S/exists" ]; then
      st=stopped; [ -f "$S/running" ] && st=running
      echo "$(cat "$S/exists") img linux arm64 $st -"
    fi ;;
  run)
    shift; name=""
    while [ "$#" -gt 0 ]; do [ "$1" = "--name" ] && name="$2"; shift; done
    echo "$name" >"$S/exists"; : >"$S/running"; rm -f "$S/owner" ;;
  start) : >"$S/running" ;;
  rm) echo "rm $*" >>"$S/rm.log"; rm -f "$S/exists" "$S/running" "$S/owner" ;;
  exec)
    shift 2
    echo "$*" >>"$S/exec.log"
    case "$1" in
      /bin/cat) [ -f "$S/owner" ] && cat "$S/owner" || exit 1 ;;
      /bin/sh) printf '%s' "$5" >"$S/owner" ;;
      systemctl) echo running ;;
    esac ;;
esac
exit 0
EOF
chmod +x "$T/bin/container"
export PATH="$T/bin:$PATH" STUB_STATE="$T/state"
unset SELUNE_MACOS_NAME SELUNE_MACOS_IMAGE

FAILS=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: expected '$2', got '$3'"; FAILS=$((FAILS + 1)); fi
}
rc_of() { local rc=0; "$@" >"$T/out" 2>&1 || rc=$?; echo "$rc"; }

# Checkout A brings the VM up.
check "up from checkout a" 0 "$(rc_of "$T/a/scripts/selune-macos.sh" up)"
check "sync keeps .lake/ (spec-build receipt) out of rsync --delete" 1 \
  "$(grep -c -- '--exclude=.lake/' "$T/state/exec.log" || true)"
check "no global safe.directory '*'" 0 "$(grep -c "safe.directory \*" "$T/state/exec.log" || true)"
check "as-selune called by absolute path" 0 "$(grep -c '^as-selune' "$T/state/exec.log" || true)"
check "up runs a capped user scope smoke test" 1 "$(grep -c 'as-selune systemd-run --user --scope' "$T/state/exec.log" || true)"

# Checkout B must neither test against nor remove A's VM.
: >"$T/state/exec.log"
check "up from checkout b refuses a's VM" 1 "$([ "$(rc_of "$T/b/scripts/selune-macos.sh" up)" -ne 0 ] && echo 1 || echo 0)"
check "checkout b never synced into a's VM" 0 "$(grep -c rsync "$T/state/exec.log" || true)"
check "run from checkout b refuses a's VM" 1 "$([ "$(rc_of "$T/b/scripts/selune-macos.sh" run true)" -ne 0 ] && echo 1 || echo 0)"
check "down from checkout b refuses a's VM" 1 "$([ "$(rc_of "$T/b/scripts/selune-macos.sh" down)" -ne 0 ] && echo 1 || echo 0)"
check "a's VM survives b's down" present "$([ -f "$T/state/exists" ] && echo present || echo absent)"

# A stopped VM is started and its owner checked before reuse; A can still remove its own.
rm -f "$T/state/running"
check "up from checkout a reuses its stopped VM" 0 "$(rc_of "$T/a/scripts/selune-macos.sh" up)"
check "down from checkout a" 0 "$(rc_of "$T/a/scripts/selune-macos.sh" down)"
check "a's VM removed" absent "$([ -f "$T/state/exists" ] && echo present || echo absent)"

echo "selune-macos suite: $FAILS failure(s)"
[ "$FAILS" -eq 0 ]
