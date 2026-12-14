#!/usr/bin/env bash
# Use a private fixture with the real MoonBit planner and real DBOS SQLite.
set -euo pipefail
cd "$(dirname "$0")/../.."
root=$PWD
tmp=$(mktemp -d "${TMPDIR:-/tmp}/dbos-recovery.XXXXXXXX")
trap 'rm -r -- "${tmp:?}"' EXIT
export DREAMSCAPE_STATE_DIR="$tmp/state"
export GIT_NO_LAZY_FETCH=1
mkdir -p "$tmp/bin" "$tmp/libs/dbos" "$tmp/libs/queue"
ln -s "$root/libs/dbos/_build" "$tmp/libs/dbos/_build"
host="$root/libs/dbos/_build/dbos-host"
cd "$tmp"
touch libs/queue/moon.mod
cat >bin/selune <<'SH'
#!/usr/bin/env bash
set -eu
test "$#" = 2 && test "$2" = queue || exit 42
echo "$1" >> calls
if test -e drift; then echo changed >> libs/queue/moon.mod; fi
if test -e fail; then exit 7; fi
if test "$1" = prove && ! test -e interrupted; then
  touch interrupted
  # Stop only the private fixture worker after the first step commits.
  kill -KILL "$PPID"
fi
SH
chmod +x bin/selune
git init --quiet --initial-branch=master
echo libs/dbos/_build >> .git/info/exclude
git add bin/selune libs/queue/moon.mod
git -c user.name="Charles Hoskinson" -c user.email="charles.hoskinson@gmail.com" commit -qm 'Local recovery test fixture'
id=$("$host" plan verify queue crash | jq -er .id)
if "$host" run verify queue crash; then exit 1; fi
test -e interrupted
if "$host" status "$id" >pending; then exit 1; fi
jq -e '.status == "PENDING" and .evidence == "unknown"' pending
"$host" run verify queue crash >recovered
jq -e '.evidence == "passed" and (.result.steps | length) == 2' recovered
test "$(grep -cx test calls)" = 1
test "$(grep -cx prove calls)" = 2
touch fail
if "$host" run verify queue reject >negative; then exit 1; fi
jq -e '.status == "SUCCESS" and .evidence == "failed" and (.result.steps | length) == 1' negative
test "$(grep -cx prove calls)" = 2
unlink fail
touch drift
if "$host" run test queue changed >output 2>error; then exit 1; fi
grep -q 'checkout changed during step' error
test "$id" != "$("$host" plan verify queue crash | jq -er .id)"
