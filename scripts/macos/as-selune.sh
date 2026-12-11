#!/bin/sh
# Run a command as the `selune` user inside its systemd user session, so that
# `systemd-run --user --scope` (libs/cells memory and task caps) is available.
# Runs as root: call system tools by absolute path, never through a user-writable PATH.
uid="$(/usr/bin/id -u selune)"
gid="$(/usr/bin/id -g selune)"
exec /usr/bin/setpriv --reuid="$uid" --regid="$gid" --init-groups --reset-env \
  /usr/bin/env HOME=/home/selune USER=selune LOGNAME=selune SHELL=/bin/bash \
  LC_ALL=C LANG=C TZ=UTC GIT_NO_LAZY_FETCH=1 \
  MOON_HOME=/opt/selune/moon ELAN_HOME=/home/selune/.elan \
  XDG_RUNTIME_DIR="/run/user/$uid" \
  DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
  PATH="/home/selune/.elan/bin:/opt/selune/moon/bin:/opt/selune/node/bin:/usr/local/bin:/usr/bin:/bin" \
  "$@"
