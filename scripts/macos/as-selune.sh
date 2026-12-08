#!/bin/sh
# Run a command as the `selune` user inside its systemd user session, so that
# `systemd-run --user --scope` (libs/cells memory and task caps) is available.
uid="$(id -u selune)"
gid="$(id -g selune)"
exec setpriv --reuid="$uid" --regid="$gid" --init-groups --reset-env \
  env HOME=/home/selune USER=selune LOGNAME=selune SHELL=/bin/bash \
  LC_ALL=C LANG=C TZ=UTC GIT_NO_LAZY_FETCH=1 \
  MOON_HOME=/opt/selune/moon ELAN_HOME=/home/selune/.elan \
  XDG_RUNTIME_DIR="/run/user/$uid" \
  DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
  PATH="/home/selune/.elan/bin:/opt/selune/moon/bin:/opt/selune/node/bin:/usr/local/bin:/usr/bin:/bin" \
  "$@"
