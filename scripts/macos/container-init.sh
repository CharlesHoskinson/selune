#!/bin/sh
# PID 1 of the `macos-dev` image: make /proc mountable by bwrap, then boot systemd.
#
# VM-per-container runtimes (Apple `container`) mask parts of /proc. The kernel then
# refuses the fresh procfs mount that `bwrap --proc` makes. Each container is its own
# VM, so removing the masks exposes nothing outside it.
set -u
for m in /proc/keys /proc/timer_list /proc/bus /proc/fs /proc/irq /proc/sys; do
  umount "$m" 2>/dev/null || true
done
exec /lib/systemd/systemd --system
