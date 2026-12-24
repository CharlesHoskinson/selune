#!/usr/bin/env bash
# Stub-based suite for selune update scan. Runs scripts/selune-update.sh (and
# the ./bin/selune update wiring) against stub gh/npm/curl/tool commands on
# PATH in a throwaway fixture; no network is used. Asserts each state word
# (current, behind, unpinned, unknown) and the all-queries-failed path.
#
# Usage: scripts/test-selune-update-scan.sh
#   UPDATE_SRC / SELUNE_SRC override the files under test.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
UPDATE_SRC="${UPDATE_SRC:-$REPO_ROOT/scripts/selune-update.sh}"
SELUNE_SRC="${SELUNE_SRC:-$REPO_ROOT/bin/selune}"
command -v jq >/dev/null 2>&1 || { echo "SKIP: jq not found" >&2; exit 0; }

T="$(mktemp -d "${TMPDIR:-/tmp}/selune-update-scan.XXXXXX")"
trap 'rm -rf "${T:?}"' EXIT

FIX="$T/repo"
mkdir -p "$FIX/scripts" "$FIX/bin" "$FIX/spec" "$T/home"
cp "$UPDATE_SRC" "$FIX/scripts/selune-update.sh"
cp "$SELUNE_SRC" "$FIX/bin/selune"
chmod +x "$FIX/scripts/selune-update.sh" "$FIX/bin/selune"
cp "$REPO_ROOT/toolchain.lock" "$FIX/toolchain.lock"
# Model the installed versions below independently of upgrades to the live lock.
sed -i '
  s/^moon = .*/moon = "0.1.20261126 (ccd306a 2026-11-26)"/
  s/^moonc = .*/moonc = "v1.0.0-rc1+3c0520448 (2026-11-26)"/
  s/^lean = .*/lean = "4.35.0"/
  s/^solvers = .*/solvers = ["z3 5.5.0", "cvc5 1.5.0", "bitwuzla 0.11.1"]/
' "$FIX/toolchain.lock"
cat >"$FIX/spec/lake-manifest.json" <<'EOF'
{"version":"1.3.0","packagesDir":".lake/packages","packages":[{"url":"https://github.com/quint-co/quint","type":"git","subDir":"lean","scope":"","rev":"8f5ca049111972f3cb64e7b4e5c18e71275b4dd3","name":"«quint-lean»","manifestFile":"lake-manifest.json","inputRev":"8f5ca049111972f3cb64e7b4e5c18e71275b4dd3","inherited":false,"configFile":"lakefile.lean"}],"name":"fixture","lakeDir":".lake","fixedToolchain":false}
EOF

STUB="$T/stub"
mkdir -p "$STUB"

cat >"$STUB/gh" <<'EOF'
#!/usr/bin/env bash
[ -n "${STUB_FAIL_ALL:-}" ] && exit 1
if [ -n "${STUB_GH_AUTH_FAIL:-}" ]; then
  echo "gh: Bad credentials (HTTP 401)" >&2
  exit 1
fi
[ "${1:-}" = "auth" ] && exit 0
case "$*" in
  *leanprover/lean4/releases/latest*) echo '{"tag_name":"v4.36.0","published_at":"2026-11-16T15:45:27Z"}' ;;
  *verse-lab/veil/tags*) echo '[{"name":"v4.36.0"}]' ;;
  *verse-lab/veil/commits/v4.36.0*)
    if [ -n "${STUB_TAG_UNDATED:-}" ]; then echo '{"sha":"abc","commit":{"committer":{}}}';
    else echo '{"sha":"abc","commit":{"committer":{"date":"2026-12-11T00:00:00Z"}}}'; fi ;;
  *quint-co/quint/commits/main*) echo '{"sha":"18a70955deadbeef","commit":{"committer":{"date":"2026-12-05T00:00:00Z"}}}' ;;
  *Z3Prover/z3/releases/latest*) echo '{"tag_name":"z3-5.5.0","published_at":"2026-12-05T00:32:38Z"}' ;;
  *cvc5/cvc5/releases/latest*) echo '{"tag_name":"cvc5-1.5.0","published_at":"2026-12-09T00:00:00Z"}' ;;
  *tree-sitter/tree-sitter/releases/latest*) echo '{"tag_name":"v0.27.2","published_at":"2026-12-01T00:00:00Z"}' ;;
  *containers/bubblewrap/releases/latest*)
    if [ -n "${STUB_BWRAP_OLD:-}" ]; then echo '{"tag_name":"v0.10.0","published_at":"2025-01-01T00:00:00Z"}';
    else echo '{"tag_name":"v0.13.1","published_at":"2026-01-01T00:00:00Z"}'; fi ;;
  *nodejs/node/releases*) echo '[{"tag_name":"v27.0.0-alpha.0.3.0","published_at":"2026-12-09T00:00:00Z","prerelease":true,"draft":false},{"tag_name":"v26.13.1","published_at":"2026-02-01T00:00:00Z","prerelease":false,"draft":false}]' ;;
  *diffblue/cbmc/releases/latest*) echo '{"tag_name":"cbmc-6.11.0","published_at":"2026-11-01T00:00:00Z"}' ;;
  *bitwuzla/bitwuzla/releases/latest*) echo '{"tag_name":"0.11.1","published_at":"2026-10-01T00:00:00Z"}' ;;
  *jasmin-lang/jasmin/tags*) echo '[{"name":"v2026.09.0"}]' ;;
  *jasmin-lang/jasmin/commits/v2026.09.0*)
    if [ -n "${STUB_TAG_UNDATED:-}" ]; then echo '{"sha":"abc","commit":{"committer":{}}}';
    else echo '{"sha":"abc","commit":{"committer":{"date":"2026-09-02T00:00:00Z"}}}'; fi ;;
  *EasyCrypt/easycrypt/tags*) echo '[{"name":"r2026.10"}]' ;;
  *EasyCrypt/easycrypt/commits/r2026.10*) echo '{"sha":"abc","commit":{"committer":{"date":"2026-10-03T00:00:00Z"}}}' ;;
  *binsec/binsec/releases/latest*) echo '{"tag_name":"0.11.3","published_at":"2026-09-01T00:00:00Z"}' ;;
  *) echo "stub gh: unhandled: $*" >&2; exit 1 ;;
esac
EOF

# Poisoned npm: the real npm CLI writes cache/log state under $HOME/.npm.
# If the scanner invokes it at all, this stub writes there (like the real
# tool) and returns a wrong version, so both the snapshot check and the
# quint checks fail. A write-free scanner must never call it.
cat >"$STUB/npm" <<'EOF'
#!/usr/bin/env bash
mkdir -p "$HOME/.npm/_cacache" "$HOME/.npm/_logs"
echo poison >"$HOME/.npm/_cacache/poison"
echo '9.9.9'
EOF

cat >"$STUB/curl" <<'EOF'
#!/usr/bin/env bash
[ -n "${STUB_FAIL_ALL:-}" ] && exit 1
case "$*" in
  *registry.npmjs.org/*quint*)
    if [ -n "${STUB_NPM_UNDATED:-}" ]; then echo '{"dist-tags":{"latest":"0.35.0"},"time":{"created":"2020-01-01T00:00:00Z","modified":"2026-01-01T00:00:00Z"}}';
    else echo '{"dist-tags":{"latest":"0.35.0"},"time":{"created":"2020-01-01T00:00:00Z","modified":"2026-01-01T00:00:00Z","0.35.0":"2025-06-15T00:00:00Z"}}'; fi ;;
  *cli.moonbitlang.com/version.json*)
    if [ -n "${STUB_MOON_RC3:-}" ]; then echo '{"items":[{"name":"moon","version":"0.1.20261218 (6ec65ea 2026-12-18)"},{"name":"moonc","version":"v1.0.0-rc3+59b6157b9 (2026-12-22)"},{"name":"moonrun","version":"moonrun 0.1.20261218 (6ec65ea 2026-12-18)"}]}';
    elif [ -n "${STUB_MOONC_STABLE:-}" ]; then echo '{"items":[{"name":"moon","version":"0.1.20261207 (454d7df 2026-12-07)"},{"name":"moonc","version":"v1.0.0 (2026-12-04)"},{"name":"moonrun","version":"moonrun 0.1.20261207 (454d7df 2026-12-07)"}]}';
    elif [ -n "${STUB_MOONC_RC1_NEW_BUILD:-}" ]; then echo '{"items":[{"name":"moon","version":"0.1.20261207 (454d7df 2026-12-07)"},{"name":"moonc","version":"v1.0.0-rc1+new (2026-12-04)"},{"name":"moonrun","version":"moonrun 0.1.20261207 (454d7df 2026-12-07)"}]}';
    else echo '{"items":[{"name":"moon","version":"0.1.20261207 (454d7df 2026-12-07)"},{"name":"moonc","version":"v1.0.0-rc2+ca74ebe6d (2026-12-04)"},{"name":"moonrun","version":"moonrun 0.1.20261207 (454d7df 2026-12-07)"}]}'; fi ;;
  *pypi.org/pypi/graphifyy/json*)
    [ -n "${STUB_PYPI_FAIL:-}" ] && exit 1
    echo '{"info":{"version":"0.9.129"},"releases":{"0.9.129":[{"upload_time":"2026-12-10T00:00:00"}]}}' ;;
  *) echo "stub curl: unhandled: $*" >&2; exit 1 ;;
esac
EOF

mk_tool() { # name body
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"$STUB/$1"
  chmod +x "$STUB/$1"
}
mk_tool moon 'echo "moon 0.1.20261126 (ccd306a 2026-11-26)"'
mk_tool moonc 'echo "v1.0.0-rc1+3c0520448 (2026-11-26)"'
mk_tool lean 'echo "Lean (version 4.35.0, x86_64-unknown-linux-gnu, commit deadbeef, Release)"'
mk_tool z3 'echo "Z3 version 5.3.3 - 64 bit"'
mk_tool cvc5 'echo "This is cvc5 version 1.4.2"'
mk_tool tree-sitter 'echo "tree-sitter 0.26.9"'
mk_tool graphify 'echo "graphify 0.9.129"'
mk_tool quint 'echo "0.35.0"'
mk_tool bwrap 'echo "bubblewrap 0.13.1"'
mk_tool node 'echo "v26.13.1"'
mk_tool cbmc 'echo "6.11.0"'
chmod +x "$STUB/gh" "$STUB/npm" "$STUB/curl"

export HOME="$T/home"
FAILS=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then
    echo "PASS $1"
  else
    echo "FAIL $1: expected '$2', got '$3'"
    FAILS=$((FAILS + 1))
  fi
}
state_of() { jq -r --arg n "$2" '[.tools[] | select(.tool == $n) | .state][0] // "absent"' <<<"$1"; }
field_of() { jq -r --arg n "$2" --arg f "$3" '[.tools[] | select(.tool == $n) | .[$f]][0] // "absent"' <<<"$1"; }

# Main run: the PyPI query fails on purpose, so graphify must be unknown.
J="$(STUB_PYPI_FAIL=1 PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json)"
check "moon behind (feed newer than pin)" behind "$(state_of "$J" moon)"
check "moonc behind (feed newer than pin)" behind "$(state_of "$J" moonc)"
check "moon upstream from feed" 0.1.20261207 "$(field_of "$J" moon upstream)"
check "moon upstream date from feed" 2026-12-07 "$(field_of "$J" moon upstream_date)"
check "lean behind" behind "$(state_of "$J" lean)"
check "lean upstream" v4.36.0 "$(field_of "$J" lean upstream)"
check "lean installed probed" 4.35.0 "$(field_of "$J" lean installed)"
check "lean pin enforced by doctor gate" "doctor Tier 2 gate (scripts/doctor.sh --strict-tier 2); spec/lean-toolchain" "$(field_of "$J" lean pin_enforced)"
check "veil unknown (rev pin incomparable with tag)" unknown "$(state_of "$J" veil)"
check "veil order incomparable" incomparable "$(field_of "$J" veil order)"
check "veil tag date from tagged commit" 2026-12-11 "$(field_of "$J" veil upstream_date)"
check "veil date provenance is tag commit" "github-tag-commit:commit.committer.date" "$(field_of "$J" veil upstream_date_source)"
check "veil pin enforcement states no gate" "none (toolchain.lock veil_rev only; lake build uses spec/lake-manifest.json, no gate checks veil_rev)" "$(field_of "$J" veil pin_enforced)"
check "jasmin tag date from tagged commit" 2026-09-02 "$(field_of "$J" jasmin upstream_date)"
check "quint date is exact version time, not modified" 2025-06-15 "$(field_of "$J" quint upstream_date)"
check "quint date provenance is registry time" "npm-registry:time[version]" "$(field_of "$J" quint upstream_date_source)"
check "lean date provenance is release published_at" "github-release:published_at" "$(field_of "$J" lean upstream_date_source)"
check "quint-lean behind (main moved)" behind "$(state_of "$J" quint-lean)"
check "quint-lean pinned from lake-manifest" 8f5ca049111972f3cb64e7b4e5c18e71275b4dd3 "$(field_of "$J" quint-lean pinned)"
check "z3 current (R1 pin 5.5.0 matches upstream)" current "$(state_of "$J" z3)"
check "cvc5 current (R1 pin 1.5.0 matches upstream)" current "$(state_of "$J" cvc5)"
check "graphify unknown when PyPI query fails" unknown "$(state_of "$J" graphify)"
check "why3 unknown (no upstream source)" unknown "$(state_of "$J" why3)"
check "quint current (npm matches pin)" current "$(state_of "$J" quint)"
check "bubblewrap current" current "$(state_of "$J" bubblewrap)"
check "node current (prerelease releases skipped)" current "$(state_of "$J" node)"
check "cbmc unpinned" unpinned "$(state_of "$J" cbmc)"
check "drwatt unpinned" unpinned "$(state_of "$J" drwatt)"
check "cbmc upstream still reported" cbmc-6.11.0 "$(field_of "$J" cbmc upstream)"
check "jasmin upstream from tags" v2026.09.0 "$(field_of "$J" jasmin upstream)"
check "node upstream skips alpha-named tags" v26.13.1 "$(field_of "$J" node upstream)"

# When PyPI answers, graphify's pin (0.9.121) is behind upstream (0.9.129).
J2="$(PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json)"
check "graphify behind when PyPI answers" behind "$(state_of "$J2" graphify)"
check "graphify order pinned-older" pinned-older "$(field_of "$J2" graphify order)"

# Newer control: pin (0.13.1) newer than upstream (0.10.0) is never behind.
J3="$(STUB_BWRAP_OLD=1 PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json)"
check "bubblewrap unknown when pin is newer than upstream" unknown "$(state_of "$J3" bubblewrap)"
check "bubblewrap order pinned-newer" pinned-newer "$(field_of "$J3" bubblewrap order)"

# Version-ordering controls (stable after its own prereleases, and
# build-only differences are incomparable, never current).
# 1.0.0 vs 1.0.0-rc2: pinned stable 1.0.0 orders after upstream rc2.
sed 's/^moonc = .*/moonc = "v1.0.0 (2026-11-26)"/' "$FIX/toolchain.lock" >"$T/lock-stable"
J6="$(PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json --lock "$T/lock-stable")"
check "1.0.0 vs 1.0.0-rc2: stable 1.0.0 is unknown, not behind" unknown "$(state_of "$J6" moonc)"
check "1.0.0 vs 1.0.0-rc2: order pinned-newer" pinned-newer "$(field_of "$J6" moonc order)"
check "1.0.0 vs 1.0.0-rc2: upstream is rc2" "v1.0.0-rc2+ca74ebe6d" "$(field_of "$J6" moonc upstream)"
# rc1 vs 1.0.0: pinned 1.0.0-rc1 orders before upstream stable 1.0.0.
J7="$(STUB_MOONC_STABLE=1 PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json)"
check "rc1 vs 1.0.0: pinned rc1 is behind stable" behind "$(state_of "$J7" moonc)"
check "rc1 vs 1.0.0: order pinned-older" pinned-older "$(field_of "$J7" moonc order)"
check "rc1 vs 1.0.0: upstream is stable 1.0.0" "v1.0.0" "$(field_of "$J7" moonc upstream)"
# rc1+old vs rc1+new: versions differing only in build are unknown.
J8="$(STUB_MOONC_RC1_NEW_BUILD=1 PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json)"
check "rc1+old vs rc1+new: build-only difference is unknown, never current" unknown "$(state_of "$J8" moonc)"
check "rc1+old vs rc1+new: order incomparable" incomparable "$(field_of "$J8" moonc order)"
check "rc1+old vs rc1+new: upstream build is preserved" "v1.0.0-rc1+new" "$(field_of "$J8" moonc upstream)"

# Check the RC2 to RC3 transition and the exact post-upgrade builds.
sed '
  s/^moon = .*/moon = "0.1.20261207 (454d7df 2026-12-07)"/
  s/^moonc = .*/moonc = "v1.0.0-rc2+ca74ebe6d (2026-12-04)"/
' "$FIX/toolchain.lock" >"$T/lock-rc2"
sed '
  s/^moon = .*/moon = "0.1.20261218 (6ec65ea 2026-12-18)"/
  s/^moonc = .*/moonc = "v1.0.0-rc3+59b6157b9 (2026-12-22)"/
' "$FIX/toolchain.lock" >"$T/lock-rc3"
J9="$(STUB_MOON_RC3=1 PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json --lock "$T/lock-rc2")"
check "rc2 moon is behind rc3" behind "$(state_of "$J9" moon)"
check "rc2 moonc is behind rc3" behind "$(state_of "$J9" moonc)"
J10="$(STUB_MOON_RC3=1 PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json --lock "$T/lock-rc3")"
check "rc3 moon matches the feed" current "$(state_of "$J10" moon)"
check "rc3 moonc matches the feed" current "$(state_of "$J10" moonc)"
check "rc3 compiler build is preserved" "v1.0.0-rc3+59b6157b9" "$(field_of "$J10" moonc upstream)"
check "rc3 compiler date comes from moonc" 2026-12-22 "$(field_of "$J10" moonc upstream_date)"

# Undated controls: a resolved version without a dating field prints "-".
J4="$(STUB_NPM_UNDATED=1 PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json)"
check "quint undated when registry time lacks the version" "-" "$(field_of "$J4" quint upstream_date)"
check "quint undated has no date provenance" "-" "$(field_of "$J4" quint upstream_date_source)"
check "quint still current when undated" current "$(state_of "$J4" quint)"
J5="$(STUB_TAG_UNDATED=1 PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json)"
check "jasmin undated when tagged commit has no date" "-" "$(field_of "$J5" jasmin upstream_date)"
check "jasmin upstream still resolved when undated" v2026.09.0 "$(field_of "$J5" jasmin upstream)"

# Write-free snapshot: a normal scan into a fresh HOME changes no file.
HOME2="$T/home2"
mkdir -p "$HOME2"
SNAP_BEFORE="$(find "$HOME2" -type f | sort)"
HOME="$HOME2" PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json >/dev/null
SNAP_AFTER="$(find "$HOME2" -type f | sort)"
check "scan writes no files under HOME" "$SNAP_BEFORE" "$SNAP_AFTER"
check "npm cache was not created" 0 "$([ -e "$HOME2/.npm" ] && echo 1 || echo 0)"
check "poisoned npm stub was not invoked in main HOME" 0 "$([ -e "$HOME/.npm" ] && echo 1 || echo 0)"

# Mixed auth control: GitHub auth fails, a public (PyPI) query succeeds.
rc=0
AUTH_OUT="$(STUB_GH_AUTH_FAIL=1 PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json 2>"$T/auth.err")" || rc=$?
check "mixed auth failure exits non-zero" 1 "$([ "$rc" -ne 0 ] && echo 1 || echo 0)"
check "mixed auth failure prints no table" "" "$AUTH_OUT"
check "mixed auth failure names authentication" 1 "$(grep -ci 'authentication failed' "$T/auth.err" || true)"

# Text mode carries the same rows and the state words.
TXT="$(PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan)"
check "text header present" 1 "$(grep -c '^tool' <<<"$TXT" || true)"
check "text lean row ends behind" behind "$(awk -F' \\| ' '$1 ~ /^lean / {print $NF}' <<<"$TXT" | tr -d ' ')"

# Wiring: ./bin/selune update scan reaches the same scanner.
JW="$(PATH="$STUB:/usr/bin:/bin" bash "$FIX/bin/selune" update scan --json)"
check "bin/selune update scan quint current" current "$(state_of "$JW" quint)"

# Failure path: every upstream query fails -> non-zero with a clear message.
rc=0
ERR="$(STUB_FAIL_ALL=1 PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" scan --json 2>&1 >/dev/null)" || rc=$?
check "all queries failed exits non-zero" 1 "$([ "$rc" -ne 0 ] && echo 1 || echo 0)"
check "failure message names offline/unauthenticated" 1 "$(grep -ci 'offline or unauthenticated' <<<"$ERR" || true)"

# Unknown subcommand is refused.
rc=0
PATH="$STUB:/usr/bin:/bin" bash "$FIX/scripts/selune-update.sh" frobnicate >/dev/null 2>&1 || rc=$?
check "unknown subcommand exits non-zero" 1 "$([ "$rc" -ne 0 ] && echo 1 || echo 0)"

echo "selune-update scan suite: $FAILS failure(s)"
[ "$FAILS" -eq 0 ]
