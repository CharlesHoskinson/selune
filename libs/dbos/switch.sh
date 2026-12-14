#!/usr/bin/env bash
# Fable operates this switch between replays. The original unit remains intact.
set -euo pipefail
umask 077
here=$(cd "$(dirname "$0")" && pwd)
export DREAMSCAPE_STATE_DIR="$HOME/.local/share/dreamscape"
export SELUNE_AGENDA_DIR="$HOME/agenda-dbos"
old=$SELUNE_AGENDA_DIR
new=$DREAMSCAPE_STATE_DIR/dbos
unit=agenda-dbos.service
dir=$HOME/.config/systemd/user
override=$dir/$unit.d/90-selune-beta.conf
cli=$old/agenda_cli.py
backup=$here/previous
exec 8>"$here/switch.lock"
flock -n 8
control(){ systemctl --user "$@" ; }
preflight(){
  test -f "$cli" && test ! -L "$cli"
  test ! -e "$override"
  test ! -e "$new/agenda.sqlite" && test ! -e "$new/agenda-state.sqlite"
  control is-active --quiet "$unit"
  grep -Fq "exec $old/.venv/bin/python $old/app.py'" "$dir/$unit"
  "$here/selune-agenda" check
  "$here/transfer" preflight
}
restore(){
  if [[ -f $new/agenda.sqlite ]]; then
    test "$(sqlite3 -readonly "$new/agenda.sqlite" "select count(*) from workflow_status where name='gate_replay' and status in ('PENDING','ENQUEUED','DELAYED')")" = 0 || { echo 'Active beta replay. Wait for completion.' >&2; return 1; }
  fi
  control stop "$unit"
  if [[ -f $new/agenda-state.sqlite ]]; then "$here/transfer" rollback; fi
  if [[ -e $override ]]; then unlink "$override"; fi
  cp -p "$backup/agenda_cli.py" "$cli.restore"
  mv "$cli.restore" "$cli"
  control daemon-reload
  control start "$unit"
  control is-active "$unit"
}
health(){
  control is-active --quiet "$unit" || return 1
  local pid
  pid=$(control show "$unit" -p MainPID --value)
  [[ $(readlink "/proc/$pid/exe") == "$here/selune-agenda" ]] || return 1
  "$here/selune-agenda" status > "$here/status.txt" || return 1
  ! grep -q 'not started' "$here/status.txt" || return 1
  "$old/.venv/bin/python" "$cli" status >"$here/compat-status.txt" || return 1
  cmp "$here/status.txt" "$here/compat-status.txt" || return 1
  for file in agenda.sqlite agenda-state.sqlite; do
    [[ $(sqlite3 -readonly "$new/$file" 'pragma integrity_check') == ok ]] || return 1
    find "/proc/$pid/fd" -maxdepth 1 -lname "$new/$file" -print -quit |grep -q . || return 1
  done
  printf 'worker %s, both databases open under %s\n' "$pid" "$new"
}
case "${1:-check}" in
 check) preflight ;;
 switch)
  preflight
  mkdir "$backup"
  cp -p "$cli" "$backup/agenda_cli.py"
  cp -p "$dir/$unit" "$backup/agenda-dbos.service"
  mkdir -p "$dir/$unit.d"
  {
    printf '[Service]\nEnvironment=DREAMSCAPE_STATE_DIR=%s\nEnvironment=SELUNE_AGENDA_DIR=%s\nExecStart=\n' "$DREAMSCAPE_STATE_DIR" "$old"
    sed -n "s|exec $old/.venv/bin/python $old/app.py'|exec $here/selune-agenda serve'|p" "$dir/$unit"
  } >"$here/dropin"
  grep -Fq "exec $here/selune-agenda serve'" "$here/dropin"
  control stop "$unit"
  trap 'echo "Restoring previous worker after failed switch" >&2; restore' EXIT
  "$here/transfer" preflight
  "$here/transfer" import
  cp "$here/compat.py" "$cli.beta"
  mv "$cli.beta" "$cli"
  cp "$here/dropin" "$override"
  control daemon-reload
  control start "$unit"
  for ((i=0;i<20;i++)); do
    if health; then trap - EXIT; exit 0; fi
    sleep 1
  done
  exit 1 ;;
 health) health ;;
 rollback) test -f "$override"; cmp "$here/dropin" "$override"; cmp "$here/compat.py" "$cli"; restore ;;
 *) exit 2 ;;
esac
