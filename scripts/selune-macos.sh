#!/bin/bash
# Run Selûne's Linux-only workflows (bwrap cells, systemd-run caps, Tier 2 proofs)
# on macOS inside an Apple `container` VM. See docs/MACOS.md.
#
# Compatible with the bash 3.2 that macOS ships.
set -eu

REPO="$(cd "$(dirname "$0")/.." && pwd -P)"
IMAGE="${SELUNE_MACOS_IMAGE:-selune-toolchain:macos-dev}"
TIER2_IMAGE="${SELUNE_MACOS_TIER2_IMAGE:-selune-toolchain:tier2}"
NAME="${SELUNE_MACOS_NAME:-selune-dev}"
MEMORY="${SELUNE_MACOS_MEMORY:-8g}"
CPUS="${SELUNE_MACOS_CPUS:-6}"
BUILD_MEMORY="${SELUNE_MACOS_BUILD_MEMORY:-16g}"
BUILD_CPUS="${SELUNE_MACOS_BUILD_CPUS:-8}"
WORKDIR=/home/selune/selune
BOOT_WAIT="${SELUNE_MACOS_BOOT_WAIT:-60}"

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

# The VM table. A failure of `container list` stops the script: an empty answer must
# never read as "no such VM".
# Sets VM_STATE to the STATE column for $NAME, or to "" when it does not exist. It runs
# in this shell, not in a command substitution, so that die really stops the script.
load_vm_state() {
  list="$(container list --all)" || die "container list --all failed"
  VM_STATE="$(printf '%s\n' "$list" | awk -v n="$NAME" '$1 == n { print $5; exit }')"
}
exists() { load_vm_state; [ -n "$VM_STATE" ]; }
is_running() { load_vm_state; [ "$VM_STATE" = "running" ]; }

in_container() {
  container exec "$NAME" /usr/local/bin/as-selune "$@"
}

# A VM belongs to this checkout when this script created it for this checkout (its
# owner label) and its /src mount comes from this checkout. It may be
# reused only if it also runs the image ID that $IMAGE names now (a rebuilt or retagged
# image needs a new VM). Both are read from the VM's configuration, which `container
# inspect` returns for stopped VMs too, so no foreign VM is ever started to check it.
require_jq() { command -v jq >/dev/null 2>&1 || die "jq not found (macOS 15 and later ship /usr/bin/jq)"; }
vm_mount_source() {
  require_jq
  container inspect "$NAME" | jq -er '.[0].configuration.mounts[] | select(.destination == "/src" or .destination == "/src/") | .source' \
    || die "cannot read the /src mount of $NAME from container inspect"
}
vm_image_digest() {
  container inspect "$NAME" | jq -er '.[0].configuration.image.descriptor.digest' \
    || die "cannot read the image digest of $NAME from container inspect"
}
# Set by this script when it creates a VM; a VM without it was made by hand or by
# another tool and is never reused or removed here.
OWNER_LABEL=selune.macos.checkout
vm_owner_label() {
  container inspect "$NAME" | jq -r --arg k "$OWNER_LABEL" '.[0].configuration.labels[$k] // empty' \
    || die "cannot read the labels of $NAME from container inspect"
}
image_digest() {
  container image inspect "$IMAGE" | jq -er '.[0].index.digest // .[0].descriptor.digest' \
    || die "cannot read the digest of image $IMAGE"
}

check_checkout() {
  src="$(vm_mount_source)" || exit 1
  src="${src%/}"
  [ -n "$src" ] || die "container $NAME has no /src mount"
  label="$(vm_owner_label)" || exit 1
  [ "$src" = "$REPO" ] && [ "$label" = "$REPO" ] && return 0
  [ "$label" = "$src" ] || echo "selune-macos: container $NAME was not created by this script ($OWNER_LABEL=${label:-<unset>})" >&2
  echo "selune-macos: container $NAME mounts another checkout at /src:" >&2
  echo "selune-macos:   found:    $src" >&2
  echo "selune-macos:   expected: $REPO" >&2
  die "set SELUNE_MACOS_NAME to use another VM, or run 'down' from that checkout"
}

check_reusable() {
  check_checkout
  have="$(vm_image_digest)" || exit 1
  want="$(image_digest)" || exit 1
  [ -n "$have" ] && [ "$have" = "$want" ] && return 0
  die "container $NAME runs image $have, but $IMAGE is now $want; run: scripts/selune-macos.sh down, then up"
}

# A degraded systemd is accepted only if the user session can run a capped scope and bwrap.
smoke_test() {
  in_container systemd-run --user --scope --quiet -p MemoryMax=64M -p TasksMax=64 true \
    || die "systemd-run --user --scope fails as selune in $NAME"
  in_container bwrap --ro-bind / / --dev /dev --proc /proc --unshare-all true \
    || die "bwrap sandbox smoke test fails as selune in $NAME"
}

wait_for_systemd() {
  i=0
  while [ "$i" -lt "$BOOT_WAIT" ]; do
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
  die "systemd did not finish booting (state: ${state:-unknown}); 'down' removes this VM"
}

cmd_build() {
  require_container
  # The builder VM defaults to 2 GB, and Lean runs out of memory building Veil's
  # dependencies. `container build` sizes the builder from its own flags.
  # Apple container 1.7 fails on build files above about 15 KB ("Stream unexpectedly
  # closed"; apple/container#735). Comment lines do not change the build, so drop
  # them, keeping line 1 (the syntax directive).
  stripped="$(mktemp -t selune-containerfile)"
  trap 'rm -f "${stripped:?}"' EXIT
  awk 'NR == 1 || !/^[[:space:]]*(#|$)/' "$REPO/Containerfile" > "$stripped"
  container build --cpus "$BUILD_CPUS" --memory "$BUILD_MEMORY" \
    -f "$stripped" --target tier2 -t "$TIER2_IMAGE" "$@" "$REPO"
  container build --cpus "$BUILD_CPUS" --memory "$BUILD_MEMORY" \
    -f "$REPO/scripts/macos/Containerfile" \
    --build-arg TIER2_IMAGE="$TIER2_IMAGE" -t "$IMAGE" "$@" "$REPO"
}

cmd_sync() {
  is_running || die "container $NAME is not running; run: scripts/selune-macos.sh up"
  check_reusable
  if [ -f "$REPO/.git" ]; then
    echo "selune-macos: warning: $REPO is a git worktree; its .git file points at a Mac path," >&2
    echo "selune-macos: so git commands fail in the container copy. Use a regular clone." >&2
  fi
  # Linux build output stays in the container: the excluded paths survive --delete.
  # .lake/ holds Lean builds and the spec-build receipt (spec/.lake) that doctor reads;
  # a Mac-built .lake must not reach the VM, and the VM's must survive each sync.
  in_container rsync -a --delete \
    --exclude=_build/ --exclude=target/ --exclude=.mooncakes/ --exclude=node_modules/ \
    --exclude=.lake/ \
    /src/ "$WORKDIR/"
}

cmd_up() {
  require_container
  load_vm_state
  state="$VM_STATE"
  if [ -n "$state" ]; then
    check_reusable
    if [ "$state" != "running" ]; then
      container start "$NAME" >/dev/null
      wait_for_systemd
    fi
    echo "selune-macos: $NAME is already running" >&2
  else
    # The /src mount and the image are recorded when the VM is created, so ownership
    # holds even if the first boot times out below.
    container run -d --name "$NAME" --memory "$MEMORY" --cpus "$CPUS" --cap-add ALL \
      --label "$OWNER_LABEL=$REPO" --volume "$REPO:/src:ro" "$IMAGE" >/dev/null
    wait_for_systemd
  fi
  smoke_test
  # Tests commit inside scratch repositories, so the container user needs an identity.
  git_name="$(git -C "$REPO" config user.name 2>/dev/null || echo selune-dev)"
  git_email="$(git -C "$REPO" config user.email 2>/dev/null || echo selune-dev@localhost)"
  in_container git config --global user.name "$git_name"
  in_container git config --global user.email "$git_email"
  in_container git config --global --replace-all safe.directory "$WORKDIR"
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
  container exec -it "$NAME" /usr/local/bin/as-selune bash -c 'cd "$0" && exec bash -l' "$WORKDIR"
}

cmd_status() {
  require_container
  list="$(container list --all)" || die "container list --all failed"
  printf '%s\n' "$list" | awk -v n="$NAME" 'NR == 1 || $1 == n'
  if is_running; then
    echo "systemd: $(container exec "$NAME" systemctl is-system-running 2>/dev/null || true)"
  fi
}

cmd_down() {
  require_container
  if ! exists; then
    echo "selune-macos: no container named $NAME" >&2
    return 0
  fi
  check_checkout
  container rm -f "$NAME" >/dev/null
  ! exists || die "container $NAME still exists after container rm -f"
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
