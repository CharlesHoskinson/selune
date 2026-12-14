#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d "${TMPDIR:-/tmp}/agenda-transfer.XXXXXXXX")
trap 'rm -r -- "${tmp:?}"' EXIT
export SELUNE_AGENDA_DIR=$tmp DREAMSCAPE_STATE_DIR=$tmp/state
legacy=$tmp/agenda.sqlite
sqlite3 "$legacy" "CREATE TABLE workflow_status(name,status,workflow_uuid,created_at);
 INSERT INTO workflow_status VALUES('agenda_item','PENDING','agenda-alpha',100000),('gate_replay','PENDING','replay-test',100000);"
sqlite3 "$tmp/state.sqlite" "CREATE TABLE sent(key PRIMARY KEY,status,ts);CREATE TABLE offsets(path PRIMARY KEY,pos);CREATE TABLE seen(key PRIMARY KEY,ts);
 INSERT INTO sent VALUES('act:alpha','sent','2026-12-13T21:00Z');INSERT INTO offsets VALUES('a',23);"
if libs/dbos/agenda-transfer.sh preflight; then exit 1; fi
sqlite3 "$legacy" "UPDATE workflow_status SET status='SUCCESS' WHERE name='gate_replay'"
sha256sum "$legacy" >"$tmp/hash"
libs/dbos/agenda-transfer.sh import
db=$tmp/state/dbos/agenda-state.sqlite
test "$(sqlite3 "$db" "SELECT last=unixepoch('2026-12-13T21:00Z') FROM clocks WHERE id='alpha'")" = 1
test "$(sqlite3 "$db" "SELECT id FROM legacy_replays")" = replay-test
test "$(sqlite3 "$db" "SELECT pos FROM offsets")" = 23
sqlite3 "$db" "UPDATE offsets SET pos=31; INSERT INTO seen VALUES('s','t')"
libs/dbos/agenda-transfer.sh rollback
test "$(sqlite3 "$tmp/state.sqlite" 'SELECT pos FROM offsets')" = 31
test "$(sqlite3 "$tmp/state.sqlite" 'SELECT count(*) FROM seen')" = 1
sha256sum -c "$tmp/hash"

# Exercise the same rollback entrypoint used by Fable. The fixture has its own
# HOME and systemctl cannot connect to the user's manager.
export HOME=$tmp/home PATH=$tmp:$PATH XDG_RUNTIME_DIR=$tmp/runtime DBUS_SESSION_BUS_ADDRESS=unix:path=$tmp/no-bus
unit=agenda-dbos.service
dir=$HOME/.config/systemd/user
old=$HOME/agenda-dbos
new=$HOME/.local/share/dreamscape/dbos
mkdir -p "$dir/$unit.d" "$old" "$new" "$tmp/previous"
cp libs/dbos/switch.sh "$tmp/switch"
cp libs/dbos/agenda-transfer.sh "$tmp/transfer"
cp "$tmp/state.sqlite" "$old/state.sqlite"
cp "$legacy" "$new/agenda.sqlite"
cp "$db" "$new/agenda-state.sqlite"
echo previous >"$tmp/previous/agenda_cli.py"
echo beta >"$tmp/compat.py"
cp "$tmp/compat.py" "$old/agenda_cli.py"
echo ExecStart=previous >"$dir/$unit"
echo ExecStart=beta >"$tmp/dropin"
cp "$tmp/dropin" "$dir/$unit.d/90-selune-beta.conf"
cat >"$tmp/systemctl" <<'SHIM'
#!/usr/bin/env bash
set -eu
test "$1" = --user
echo "$2" >>"$HOME/calls"
SHIM
chmod +x "$tmp/systemctl"
test "$(command -v systemctl)" = "$tmp/systemctl"
sqlite3 "$new/agenda-state.sqlite" 'UPDATE offsets SET pos=42'
sqlite3 "$new/agenda.sqlite" "UPDATE workflow_status SET status='PENDING' WHERE name='gate_replay'"
if "$tmp/switch" rollback; then exit 1; fi
test ! -e "$HOME/calls"
cmp "$tmp/compat.py" "$old/agenda_cli.py"
sqlite3 "$new/agenda.sqlite" "UPDATE workflow_status SET status='SUCCESS' WHERE name='gate_replay'"
sha256sum "$new"/*.sqlite >"$tmp/history"
"$tmp/switch" rollback
cmp "$tmp/previous/agenda_cli.py" "$old/agenda_cli.py"
test ! -e "$dir/$unit.d/90-selune-beta.conf"
grep -qx ExecStart=previous "$dir/$unit"
diff -u <(printf '%s\n' stop daemon-reload start is-active) "$HOME/calls"
test "$(sqlite3 "$old/state.sqlite" 'SELECT pos FROM offsets')" = 42
sha256sum -c "$tmp/history"
