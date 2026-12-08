# Selûne on macOS

Selûne's Tier 0 workflows run natively on macOS. The Linux-only parts do not:

- The `bwrap` cell sandboxes, which need Linux namespaces
- The `systemd-run --user --scope` caps, which need cgroup v2. The cells library (`libs/cells`) runs every validation through them, so on macOS cells cannot land candidates.

This guide runs those parts in a Linux VM using Apple's
[`container`](https://github.com/apple/container) tool. Each container is its
own lightweight VM, so `bwrap`, systemd and the Tier 2 proof tools run
unchanged. Your editor and Git stay on the Mac.

## Requirements

- Apple silicon and macOS 26 or later
- Homebrew
- About 8 GB of memory free for the VM (configurable)

## Set up

```sh
brew install container
container system start                    # first run offers to install the Linux kernel
scripts/selune-macos.sh build             # tier2 image, then the macOS layer
scripts/selune-macos.sh up                # boot the VM and copy the checkout in
scripts/selune-macos.sh doctor            # Tier 0, 1 and 2 should report READY
```

The first build compiles Veil's Lean dependencies and takes most of an hour.
Later builds reuse cached layers. The builder VM gets 16 GB and 8 CPUs
(`SELUNE_MACOS_BUILD_MEMORY`, `SELUNE_MACOS_BUILD_CPUS`). With the 2 GB
default, Lean is killed for lack of memory while building `Auto.EmbedLam.LamPrep`.

## Daily use

```sh
scripts/selune-macos.sh run ./bin/selune test libs/cells
scripts/selune-macos.sh run ./bin/selune mars check examples/hello-selune/obligations.mars --fresh
scripts/selune-macos.sh shell             # interactive shell in the container's copy
scripts/selune-macos.sh down              # stop the VM; the image is kept
```

Edit on the Mac. The `run` and `shell` commands first copy the checkout into the container
(`rsync --delete`, one way). Linux build output (`_build/`, `target/`,
`.mooncakes/`) stays in the container, so it never mixes with macOS builds.
Anything else you create inside the container is lost on the next sync: commit
from the Mac.

Use a regular clone, not a git worktree. A worktree's `.git` file points at a
path on the Mac, so git commands fail in the container's copy.

The script mounts the checkout read-only at `/src`. Set `SELUNE_MACOS_MEMORY`
and `SELUNE_MACOS_CPUS` to resize the VM.

## How it works

| Piece | What it does |
|---|---|
| `Containerfile`, target `tier2` | The shared toolchain image: MoonBit, `bwrap`, Node, Quint, Z3, cvc5, Lean and Veil at the `toolchain.lock` pins |
| `scripts/macos/Containerfile` | Adds systemd and a lingering user session for `selune` on top of `tier2` |
| `scripts/macos/container-init.sh` | PID 1. It removes the runtime's `/proc` masks, then starts systemd. With the masks in place, the kernel refuses the fresh procfs mount that `bwrap --proc` makes. |
| `scripts/macos/as-selune.sh` | Runs a command as `selune` inside the user session, so `systemd-run --user` works |
| `scripts/selune-macos.sh` | Builds, starts, syncs and runs. It works with the bash 3.2 that macOS ships. |

Apple `container` 1.7 fails on build files larger than about 15 KB, with
`Stream unexpectedly closed`. Its own error message gives the limit as 16 KiB
([apple/container#735](https://github.com/apple/container/issues/735)). The
top-level `Containerfile` is above that, so `build` strips its comment lines
first, which does not change the build. The macOS layer lives in its own file
for the same reason.

The container runs with `--cap-add ALL`, which it needs to remove the `/proc`
masks and boot systemd. That is acceptable because the boundary is the
container's VM, not the capability set. Do not use these flags with a runtime
that shares the host kernel, such as Docker on Linux.

## Git version

The cells library needs Git 2.51 or later. Before 2.51, `git gc` passes the refs it
packs to the `reference-transaction` hook, and the cells hub hook vetoes the
collector's `prune_now`. Debian 13, for example, ships Git 2.47. The images take
Git from Debian backports, and `doctor` warns about older versions. On the Mac
itself, use Homebrew Git rather than the Git that ships with Xcode.

## Native macOS, without the VM

Tier 0 runs natively. Two caveats apply:

- The `./bin/selune` script needs bash 4 or later. Under the bash 3.2 that macOS ships, it fails on empty-array expansion under `set -u`. Run `brew install bash`.
- The MARS process stub (`libs/mars/cmd/proc_stub.c`) defines `_DARWIN_C_SOURCE`. Without it, `_POSIX_C_SOURCE` hides `mkdtemp` on macOS and the native MARS CLI does not build.
