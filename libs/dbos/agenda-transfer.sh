#!/usr/bin/env bash
# Transfer notification state while both workers are stopped. Their DBOS
# journals have different schemas and must never be opened by the other SDK.
set -euo pipefail
umask 077
old=${SELUNE_AGENDA_DIR:-$HOME/agenda-dbos}
new=${DREAMSCAPE_STATE_DIR:-$HOME/.local/share/dreamscape}/dbos
[[ $old = /* && $new = /* && $old != *"'"* && $new != *"'"* && ! -L $new ]]
mkdir -p "$new"
test "$(realpath "$old")" != "$(realpath "$new")"
legacy=$old/agenda.sqlite
state=$old/state.sqlite
copy=$new/agenda-state.sqlite
for f in "$legacy" "$state" "$copy" "$new/agenda.sqlite"; do test ! -L "$f"; done
idle() {
  test "$(sqlite3 -readonly "$1" "SELECT count(*) FROM workflow_status WHERE name='gate_replay' AND status IN ('PENDING','ENQUEUED','DELAYED')")" = 0 || {
    echo 'Wait for active gate replays before switching.' >&2
    exit 1
  }
}
case "${1:-}" in
  preflight) idle "$legacy"; test "$(sqlite3 -readonly "$state" 'PRAGMA integrity_check')" = ok ;;
  import)
    idle "$legacy"
    test ! -e "$copy" && test ! -e "$new/agenda.sqlite" || { echo "Existing Dreamscape agenda needs reconciliation." >&2; exit 1; }
    tmp=$(mktemp "$new/agenda-state.XXXXXXXX")
    trap 'rm -- "${tmp:?}"' EXIT
    sqlite3 -readonly "$state" ".backup '$tmp'"
    sqlite3 -bail "$tmp" <<SQL
ATTACH DATABASE 'file:$legacy?mode=ro' AS legacy;
BEGIN IMMEDIATE;
CREATE TABLE clocks(id TEXT PRIMARY KEY,last INTEGER);
CREATE TABLE legacy_replays(id TEXT PRIMARY KEY);
INSERT INTO legacy_replays SELECT workflow_uuid FROM legacy.workflow_status WHERE name='gate_replay';
INSERT INTO clocks SELECT substr(workflow_uuid,8),created_at / 1000 FROM legacy.workflow_status WHERE name='agenda_item';
UPDATE clocks SET last=max(last,coalesce((SELECT max(unixepoch(ts)) FROM sent WHERE status='sent' AND
 (key='act:'||clocks.id OR substr(key,1,length('rem:'||clocks.id||':'))='rem:'||clocks.id||':')),last));
COMMIT;
SQL
    test "$(sqlite3 "$tmp" 'PRAGMA integrity_check')" = ok
    ln "$tmp" "$copy"
    ;;
  rollback)
    if [[ -f $new/agenda.sqlite ]]; then idle "$new/agenda.sqlite"; fi
    sqlite3 -bail "$state" <<SQL
ATTACH DATABASE 'file:$copy?mode=ro' AS beta;
BEGIN IMMEDIATE;
INSERT OR REPLACE INTO sent SELECT * FROM beta.sent;
INSERT OR REPLACE INTO offsets SELECT * FROM beta.offsets;
INSERT OR IGNORE INTO seen SELECT * FROM beta.seen;
COMMIT;
SQL
    ;;
  *) echo "Use preflight, import or rollback" >&2; exit 2 ;;
esac
