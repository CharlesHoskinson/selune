#!/usr/bin/env bash
# Regression suite for scripts/selune-macos.sh (PR #19 audit fixes). Runs against a stub
# Apple `container` CLI, so it needs neither macOS nor a VM. Zero Python.
#
# Usage: scripts/test-selune-macos.sh
#   MACOS_SRC overrides the script under test (used to record the before-fix result).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MACOS_SRC="${MACOS_SRC:-$SCRIPT_DIR/selune-macos.sh}"
command -v jq >/dev/null 2>&1 || { echo "SKIP: jq not found" >&2; exit 0; }

T="$(mktemp -d "${TMPDIR:-/tmp}/selune-macos-test.XXXXXX")"
T="$(cd "${T:?}" && pwd -P)"
trap 'rm -rf "${T:?}"' EXIT

for c in a b; do
  mkdir -p "$T/$c/scripts"
  cp "$MACOS_SRC" "$T/$c/scripts/selune-macos.sh"
  chmod +x "$T/$c/scripts/selune-macos.sh"
done
mkdir -p "$T/bin" "$T/state"
echo "sha256:1111" >"$T/state/image_digest"
# Stub `container`: one VM. Its state lives in $STUB_STATE: exists (name), running,
# mount (the /src source), vm_digest (its image); image_digest is what the tag names now.
# STUB_LIST_FAIL makes `list` fail, STUB_RM_NOOP makes `rm` a no-op, STUB_SYSTEMD is
# the systemd state the VM reports.
cat >"$T/bin/container" <<'EOF'
#!/usr/bin/env bash
S="${STUB_STATE:?}"
case "$1" in
  system) exit 0 ;;
  list)
    [ -n "${STUB_LIST_FAIL:-}" ] && { echo "XPC connection error" >&2; exit 1; }
    echo "ID IMAGE OS ARCH STATE ADDR"
    if [ -f "$S/exists" ]; then
      st=stopped; [ -f "$S/running" ] && st=running
      echo "$(cat "$S/exists") img linux arm64 $st -"
    fi ;;
  inspect)
    [ -f "$S/exists" ] || exit 1
    printf '[{"configuration":{"labels":%s,"mounts":[{"source":"%s","destination":"/src"}],"image":{"reference":"img","descriptor":{"digest":"%s"}}}}]\n' \
      "$(cat "$S/labels")" "$(cat "$S/mount")" "$(cat "$S/vm_digest")" ;;
  image)
    printf '[{"name":"img","index":{"digest":"%s"}}]\n' "$(cat "$S/image_digest")" ;;
  run)
    shift; name=""; mount=""; labels="{}"
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --name) name="$2" ;;
        --volume) mount="${2%%:/src*}" ;;
        --label) labels="$(jq -cn --arg k "${2%%=*}" --arg v "${2#*=}" '{($k): $v}')" ;;
      esac
      shift
    done
    echo "$name" >"$S/exists"; : >"$S/running"; echo "$labels" >"$S/labels"
    echo "$mount" >"$S/mount"; cp "$S/image_digest" "$S/vm_digest" ;;
  start) echo "start $2" >>"$S/start.log"; : >"$S/running" ;;
  rm)
    echo "rm $*" >>"$S/rm.log"
    [ -n "${STUB_RM_NOOP:-}" ] || rm -f "${S:?}/exists" "${S:?}/running" "${S:?}/mount" "${S:?}/vm_digest" "${S:?}/labels" ;;
  exec)
    shift 2
    echo "$*" >>"$S/exec.log"
    case "$1" in
      systemctl) echo "${STUB_SYSTEMD:-running}" ;;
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
fails() { [ "$(rc_of "$@")" -ne 0 ] && echo 1 || echo 0; }
vm() { [ -f "$T/state/exists" ] && echo present || echo absent; }
count() { if [ -f "$2" ]; then grep -c -- "$1" "$2" || true; else echo 0; fi; }
A="$T/a/scripts/selune-macos.sh"
B="$T/b/scripts/selune-macos.sh"

# Checkout A brings the VM up.
check "up from checkout a" 0 "$(rc_of "$A" up)"
check "sync keeps .lake/ (spec-build receipt) out of rsync --delete" 1 "$(count '--exclude=.lake/' "$T/state/exec.log")"
check "no global safe.directory '*'" 0 "$(count "safe.directory \*" "$T/state/exec.log")"
check "as-selune called by absolute path" 0 "$(count '^as-selune' "$T/state/exec.log")"
check "up runs a capped user scope smoke test" 1 "$(count 'as-selune systemd-run --user --scope' "$T/state/exec.log")"

# Checkout B must neither test against nor remove A's VM (its /src mount is A's).
: >"$T/state/exec.log"
check "up from checkout b refuses a's VM" 1 "$(fails "$B" up)"
check "checkout b never synced into a's VM" 0 "$(count rsync "$T/state/exec.log")"
check "run from checkout b refuses a's VM" 1 "$(fails "$B" run true)"
check "down from checkout b refuses a's VM" 1 "$(fails "$B" down)"
check "a's VM survives b's down" present "$(vm)"

# A stopped VM is checked before it is started: B never starts it, A reuses it.
rm -f "${T:?}/state/running"
check "up from checkout b refuses a's stopped VM" 1 "$(fails "$B" up)"
check "down from checkout b refuses a's stopped VM" 1 "$(fails "$B" down)"
check "checkout b never started a's stopped VM" 0 "$(count start "$T/state/start.log")"
check "up from checkout a restarts its stopped VM" 0 "$(rc_of "$A" up)"
check "checkout a started its own VM" 1 "$(count start "$T/state/start.log")"

# A rebuilt or retagged image: the VM is not reused, but its checkout can still remove it.
echo "sha256:2222" >"$T/state/image_digest"
check "run refuses a VM on a stale image" 1 "$(fails "$A" run true)"
check "up refuses a VM on a stale image" 1 "$(fails "$A" up)"
check "down removes its own VM on a stale image" 0 "$(rc_of "$A" down)"
check "VM gone after down" absent "$(vm)"

# A first boot that times out still leaves a VM its checkout can remove.
check "up fails when systemd never boots" 1 "$(STUB_SYSTEMD=starting SELUNE_MACOS_BOOT_WAIT=1 fails "$A" up)"
check "down removes the VM after a boot timeout" 0 "$(rc_of "$A" down)"
check "VM gone after timeout down" absent "$(vm)"

# container list failures and an rm that leaves the VM behind are errors, not "absent".
check "up from checkout a again" 0 "$(rc_of "$A" up)"
check "down fails when container list fails" 1 "$(STUB_LIST_FAIL=1 fails "$A" down)"
check "up fails when container list fails" 1 "$(STUB_LIST_FAIL=1 fails "$A" up)"
check "down fails when the VM still exists after rm" 1 "$(STUB_RM_NOOP=1 fails "$A" down)"
check "down from checkout a" 0 "$(rc_of "$A" down)"
check "a's VM removed" absent "$(vm)"

# A VM with this checkout's /src mount that this script did not create (no owner label)
# is neither reused nor removed.
container run -d --name selune-dev --volume "$T/a:/src:ro" img >/dev/null
check "up refuses a hand-made VM on this checkout" 1 "$(fails "$A" up)"
check "down refuses a hand-made VM on this checkout" 1 "$(fails "$A" down)"
check "hand-made VM survives down" present "$(vm)"
container rm -f selune-dev

echo "selune-macos suite: $FAILS failure(s)"
[ "$FAILS" -eq 0 ]
