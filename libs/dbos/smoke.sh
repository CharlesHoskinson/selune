#!/usr/bin/env bash
# Exercise DBOS persistence across distinct CLI processes in a private state root.
set -euo pipefail
cd "$(dirname "$0")/../.."
state="$(mktemp -d "${TMPDIR:-/tmp}/selune-dbos.XXXXXXXX")"
trap 'rm -r -- "${state:?}"' EXIT
export DREAMSCAPE_STATE_DIR="$state"
cli=./bin/selune
if "$cli" dbos plan dreamscape purge invalid; then exit 1; fi
"$cli" dbos plan dreamscape status replay > "$state/plan"
test ! -e "$state/dbos/workflows.sqlite"
mkdir -p "$state/workspaces/fixture"
for f in authority kg; do sqlite3 "$state/workspaces/fixture/$f.sqlite" "create table sentinel(id integer)"; done
sha256sum "$state"/workspaces/fixture/*.sqlite >"$state/digests"
id=$(jq -er .id "$state/plan")
"$cli" dreamscape dbos run dreamscape status replay > "$state/first"
jq -e --arg id "$id" '.id == $id and .evidence == "passed" and .result.steps[0].snapshot.command == "status"' "$state/first"
"$cli" dbos run dreamscape status replay > "$state/replay"
"$cli" dbos status "$id" > "$state/status"
cmp "$state/first" "$state/replay"
cmp "$state/first" "$state/status"
sha256sum -c "$state/digests"
"$cli" dbos run test dbos tests | jq -e '.evidence == "passed" and .result.steps[0].code == 0'
test "$(sqlite3 "$state/dbos/workflows.sqlite" 'PRAGMA integrity_check')" = ok
test "$(sqlite3 "$state/dbos/workflows.sqlite" 'SELECT count(*) FROM operation_outputs')" = 2
db=$state/dbos/workflows.sqlite
if "$cli" dbos status "${id%:*}:missing"; then exit 1; fi
test "$(sqlite3 "$db" 'SELECT count(*) FROM workflow_status')" = 2
if flock "$db.lock" "$cli" dbos run test dbos locked 2>"$state/locked"; then exit 1; fi
grep -q 'executor lock' "$state/locked"
if DREAMSCAPE_STATE_DIR=relative "$cli" dbos run test dbos path; then exit 1; fi
mkdir -p "$state/other/dbos"
ln -s "$db" "$state/other/dbos/workflows.sqlite"
if DREAMSCAPE_STATE_DIR="$state/other" "$cli" dbos run test dbos link; then exit 1; fi
test "$(sqlite3 "$db" 'SELECT count(*) FROM workflow_status')" = 2
