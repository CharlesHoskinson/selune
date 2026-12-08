#!/bin/bash
# Run Selûne's Linux-only workflows (bwrap cells, systemd-run caps, Tier 2 proofs)
# on macOS inside an Apple `container` VM. See docs/MACOS.md.
#
# Compatible with the bash 3.2 that macOS ships.
set -eu

REPO="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="${SELUNE_MACOS_IMAGE:-selune-toolchain:macos-dev}"
TIER2_IMAGE="${SELUNE_MACOS_TIER2_IMAGE:-selune-toolchain:tier2}"
NAME="${SELUNE_MACOS_NAME:-selune-dev}"
MEMORY="${SELUNE_MACOS_MEMORY:-8g}"
CPUS="${SELUNE_MACOS_CPUS:-6}"
BUILD_MEMORY="${SELUNE_MACOS_BUILD_MEMORY:-16g}"
BUILD_CPUS="${SELUNE_MACOS_BUILD_CPUS:-8}"
WORKDIR=/home/selune/selune

die() { echo "selune-macos: $*" >&2; exit 1; }

usage() {
  cat <<EOF
Usage: scripts/selune-macos.sh <command> [args]

  build [--no-cache]  Build the tier2 image, then the macOS layer on top of it
  up                  Start the container, wait for systemd, copy the checkout in
  sync                Copy the checkout into the container again (one-way, Mac -> container)
  run <cmd> [args]    Sync, then run a command in the container's copy of the repository
  shell               Sync, then open a shell in the container's copy
  doctor              Shortcut for: run ./bin/selune doctor
  status              Show the container and its systemd state
  down                Stop and remove the container (the image is kept)

Environment: SELUNE_MACOS_IMAGE ($IMAGE), SELUNE_MACOS_NAME ($NAME),
             SELUNE_MACOS_MEMORY ($MEMORY), SELUNE_MACOS_CPUS ($CPUS),
             SELUNE_MACOS_BUILD_MEMORY ($BUILD_MEMORY), SELUNE_MACOS_BUILD_CPUS ($BUILD_CPUS)
EOF
}

require_container() {
  command -v container >/dev/null 2>&1 \
    || die "Apple container not found. Install it with: brew install container"
  if ! container system status >/dev/null 2>&1; then
    echo "selune-macos: starting the container service" >&2
    container system start
  fi
}

is_running() {
  container list 2>/dev/null | awk -v n="$NAME" '$1 == n && $5 == "running" { found = 1 } END { exit !found }'
}

in_container() {
  container exec "$NAME" as-selune "$@"
}

wait_for_systemd() {
  i=0
  while [ "$i" -lt 60 ]; do
    state="$(container exec "$NAME" systemctl is-system-running 2>/dev/null || true)"
    case "$state" in
      running) return 0 ;;
      degraded)
        container exec "$NAME" systemctl --failed --no-legend >&2 || true
        return 0 ;;
    esac
    sleep 1
    i=$((i + 1))
  done
  die "systemd did not finish booting (state: ${state:-unknown})"
}

cmd_build() {
  require_container
  # The builder VM defaults to 2 GB, and Lean runs out of memory building Veil's
  # dependencies. `container build` sizes the builder from its own flags.
  # Apple container 1.7 fails on build files above about 15 KB ("Stream unexpectedly
  # closed"; apple/container#735). Comment lines do not change the build, so drop
  # them, keeping line 1 (the syntax directive).
  stripped="$(mktemp -t selune-containerfile)"
  trap 'rm -f "$stripped"' EXIT
  awk 'NR == 1 || !/^[[:space:]]*(#|$)/' "$REPO/Containerfile" > "$stripped"
  container build --cpus "$BUILD_CPUS" --memory "$BUILD_MEMORY" \
    -f "$stripped" --target tier2 -t "$TIER2_IMAGE" "$@" "$REPO"
  container build --cpus "$BUILD_CPUS" --memory "$BUILD_MEMORY" \
    -f "$REPO/scripts/macos/Containerfile" \
    --build-arg TIER2_IMAGE="$TIER2_IMAGE" -t "$IMAGE" "$@" "$REPO"
}

cmd_sync() {
  is_running || die "container $NAME is not running; run: scripts/selune-macos.sh up"
  if [ -f "$REPO/.git" ]; then
    echo "selune-macos: warning: $REPO is a git worktree; its .git file points at a Mac path," >&2
    echo "selune-macos: so git commands fail in the container copy. Use a regular clone." >&2
  fi
  # Linux build output stays in the container: the excluded paths survive --delete.
  in_container rsync -a --delete \
    --exclude=_build/ --exclude=target/ --exclude=.mooncakes/ --exclude=node_modules/ \
    /src/ "$WORKDIR/"
}

cmd_up() {
  require_container
  if is_running; then
    echo "selune-macos: $NAME is already running" >&2
  else
    container rm -f "$NAME" >/dev/null 2>&1 || true
    container run -d --name "$NAME" --memory "$MEMORY" --cpus "$CPUS" --cap-add ALL \
      --volume "$REPO:/src:ro" "$IMAGE" >/dev/null
    wait_for_systemd
  fi
  # Tests commit inside scratch repositories, so the container user needs an identity.
  git_name="$(git -C "$REPO" config user.name 2>/dev/null || echo selune-dev)"
  git_email="$(git -C "$REPO" config user.email 2>/dev/null || echo selune-dev@localhost)"
  in_container git config --global user.name "$git_name"
  in_container git config --global user.email "$git_email"
  in_container git config --global --add safe.directory '*'
  in_container mkdir -p "$WORKDIR"
  cmd_sync
  in_container bash -c "cd $WORKDIR && moon update >/dev/null"
  echo "selune-macos: $NAME is up; try: scripts/selune-macos.sh doctor" >&2
}

cmd_run() {
  [ "$#" -gt 0 ] || die "run needs a command"
  cmd_sync
  # shellcheck disable=SC2016  # expanded by the container's bash, not this one
  in_container bash -c 'cd "$0" && exec "$@"' "$WORKDIR" "$@"
}

cmd_shell() {
  cmd_sync
  # shellcheck disable=SC2016  # expanded by the container's bash, not this one
  container exec -it "$NAME" as-selune bash -c 'cd "$0" && exec bash -l' "$WORKDIR"
}

cmd_status() {
  require_container
  container list --all 2>/dev/null | awk -v n="$NAME" 'NR == 1 || $1 == n'
  if is_running; then
    echo "systemd: $(container exec "$NAME" systemctl is-system-running 2>/dev/null || true)"
  fi
}

cmd_down() {
  require_container
  container rm -f "$NAME" >/dev/null 2>&1 || true
  echo "selune-macos: $NAME removed" >&2
}

[ "$#" -gt 0 ] || { usage; exit 2; }
sub="$1"
shift
case "$sub" in
  build)  cmd_build "$@" ;;
  up)     cmd_up ;;
  sync)   cmd_sync ;;
  run)    cmd_run "$@" ;;
  shell)  cmd_shell ;;
  doctor) cmd_run ./bin/selune doctor "$@" ;;
  status) cmd_status ;;
  down)   cmd_down ;;
  -h|--help|help) usage ;;
  *) usage; exit 2 ;;
esac
