#!/usr/bin/env bash
# Private worker, mock pane transport, real SQLite journal and capped replay jobs.
set -euo pipefail
cd "$(dirname "$0")/../.."
worker=$PWD/libs/dbos/_build/selune-agenda
tmp=$(mktemp -d "${TMPDIR:-/tmp}/agenda-test.XXXXXXXX")
pid=
cleanup_agenda_test() {
  if [[ -n $pid ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" || true; fi
  if [[ -s $tmp/worker.log ]]; then tail -8 "$tmp/worker.log" >&2; fi
  rm -r -- "${tmp:?}"
}
trap cleanup_agenda_test EXIT
export SELUNE_AGENDA_DIR=$tmp DREAMSCAPE_STATE_DIR=$tmp/state PATH=$tmp:$PATH
cat >"$tmp/herdr" <<'SH'
#!/usr/bin/env bash
case "$1 $2" in
  'pane list') echo '{"result":{"panes":[{"pane_id":"fake","agent":"claude","agent_status":"idle"}]}}' ;;
  'agent prompt') test "$3" = fake || exit 3; echo "$4" >> "$SELUNE_AGENDA_DIR/messages"; echo '{"result":{"type":"agent_prompted"}}' ;;
  *) exit 4 ;;
esac
SH
chmod +x "$tmp/herdr"
test "$(command -v herdr)" = "$tmp/herdr"
cd "$tmp"
touch lead messages
printf '{"lead_pane":"fake","lead_log":"%s/lead","items":[{"id":"first","actionable":"true","title":"test"},{"id":"prior","actionable":"true","title":"old"}]}' "$tmp" >agenda.json
mkdir -p state/dbos
sqlite3 state/dbos/agenda-state.sqlite "CREATE TABLE sent(key TEXT PRIMARY KEY,status TEXT,ts TEXT);INSERT INTO sent VALUES('act:prior','sent','2026-01-01T00:00Z');"
db=state/dbos/agenda.sqlite
wait_for_agenda() {
  for ((i=0;i<250;i++)); do
    if "$@" 2>/dev/null; then return; fi
    kill -0 "$pid" || exit 1
    sleep .2
  done
  echo "worker timeout waiting for $*" >&2
  exit 1
}
"$worker" serve >worker.log 2>&1 & pid=$!
wait_for_agenda grep -q 'ACTIONABLE first' messages
! grep -q 'ACTIONABLE prior' messages
"$worker" status | grep -q 'first.*PENDING'
"$worker" done first
"$worker" status | grep -q 'first.*DONE'
cat >jobs.json <<'JSON'
[{"name":"first","cmd":"echo done >> first.log","mem_g":1},{"name":"interrupt","cmd":"if ! test -e interrupted; then touch interrupted; sleep 3; fi; exit 7","expect_rc":7,"mem_g":1}]
JSON
"$worker" replay testgate cpu jobs.json
wait_for_agenda test -e interrupted
kill -KILL "$pid"
wait "$pid" || true
pid=
"$worker" serve >>worker.log 2>&1 & pid=$!
wait_for_agenda grep -q 'testgate MATCHES EXPECTED' messages
test "$(wc -l < first.log)" = 1
test "$(grep -c 'testgate MATCHES EXPECTED' messages)" = 1
test "$(grep -c 'ACTIONABLE first' messages)" = 1
test "$(grep -c 'ACTIONABLE prior' messages)" = 0
test -f replays/testgate.interrupt.log
printf '[{"name":"negative","cmd":"exit 3","mem_g":1}]' >jobs.json
"$worker" replay different gpu jobs.json
wait_for_agenda grep -q 'different MISMATCH' messages
grep -Fq "negative rc 3 (want 0," messages
grep -Fq "log $tmp/replays/different.negative.log" messages
test "$(sqlite3 "$db" 'PRAGMA integrity_check')" = ok
replays_committed() {
  test "$(sqlite3 "$db" "SELECT count(*) FROM workflow_status WHERE name='gate_replay' AND status='SUCCESS'")" = 2
}
wait_for_agenda replays_committed
test "$(sqlite3 "$db" "SELECT count(*) FROM queues WHERE (name='cpu' AND worker_concurrency=2) OR (name='gpu' AND worker_concurrency=1)")" = 2
