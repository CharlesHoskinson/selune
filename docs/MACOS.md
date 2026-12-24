# Selûne on macOS

Selûne's Tier 0 workflows run natively on macOS on MoonBit 1.0 RC3 (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`). The Linux-only parts do not:

- `scripts/install-locked-tools.sh`, which targets Linux (`linux-x86_64` and `linux-aarch64`) only
- The `bwrap` cell sandboxes, which need Linux namespaces
- The `systemd-run --user --scope` caps, which need cgroup v2. The cells library (`libs/cells`) runs every validation through them, so on macOS cells cannot land candidates.

This guide runs those parts in a Linux VM using Apple's
[`container`](https://github.com/apple/container) tool. Each container is its
own lightweight VM, so `bwrap`, systemd and the Tier 2 proof tools run
unchanged. Your editor and Git stay on the Mac.

## Requirements

- Apple silicon and macOS 26 or later
- Homebrew
- About 16 GB of memory free for the VM (configurable), for the Tier 2 proof build

## Set up

```sh
brew install container
container system start                    # first run offers to install the Linux kernel
scripts/selune-macos.sh build             # tier2 image, then the macOS layer
SELUNE_MACOS_MEMORY=16g scripts/selune-macos.sh up   # boot the VM and copy the checkout in
scripts/selune-macos.sh run ./bin/selune spec-build  # build spec/ and write its Tier 2 receipt
scripts/selune-macos.sh doctor --strict-tier 2   # fails unless Tier 0, 1 and 2 are READY
```

The first build compiles Veil's Lean dependencies and takes most of an hour.
Later builds reuse cached layers.

`spec-build` runs Lean under a 12 GB cap (`SELUNE_MEMORY_MAX`), so the VM needs
16 GB. The default VM gets 8 GB (`SELUNE_MACOS_MEMORY=8g`), which is enough for
Tier 0 and 1 work but not for `spec-build`. The memory is fixed when the VM is
created: to resize it, run `down`, then `up` again with the new value. Until
`spec-build` has written `spec/.lake/selune-formal-bootstrap.json` inside the VM,
`doctor` reports Tier 2 as NEEDS SETUP. The builder VM gets 16 GB and 8 CPUs
(`SELUNE_MACOS_BUILD_MEMORY`, `SELUNE_MACOS_BUILD_CPUS`). With the 2 GB
default, Lean is killed for lack of memory while building `Auto.EmbedLam.LamPrep`.

## Daily use

```sh
scripts/selune-macos.sh run ./bin/selune test libs/cells
scripts/selune-macos.sh run ./bin/selune mars check examples/hello-selune/obligations.mars --fresh  # mars1 1.1.0
scripts/selune-macos.sh run ./bin/selune dbos plan test cells HEAD run-001   # offline plan only
scripts/selune-macos.sh run ./bin/selune update scan                         # read-only lag check
scripts/selune-macos.sh shell             # interactive shell in the container's copy
scripts/selune-macos.sh down              # stop the VM; the image is kept
```

Edit on the Mac. The `run` and `shell` commands first copy the checkout into the container
(`rsync --delete`, one way). Linux build output (`_build/`, `target/`,
`.mooncakes/`, `node_modules/`, `.lake/`) stays in the container, so it never mixes with macOS builds.
The `spec/.lake` receipt that `spec-build` writes therefore survives each sync.
Anything else you create inside the container is lost on the next sync: commit
from the Mac.

Use a regular clone, not a git worktree. A worktree's `.git` file points at a
path on the Mac, so git commands fail in the container's copy.

The script mounts the checkout read-only at `/src`. A VM belongs to the checkout
whose path its `/src` mount comes from, as `container inspect` reports it. The script
refuses to sync into, run in, start or remove a VM that another checkout created, so
give each checkout its own `SELUNE_MACOS_NAME`. It also refuses to reuse a VM whose
image digest differs from the one `SELUNE_MACOS_IMAGE` names now: after a rebuild,
run `down`, then `up`. These checks need `jq`, which macOS ships.
`up` also checks that a capped `systemd-run --user --scope` and a `bwrap` sandbox
work as `selune` before it reports the VM ready. Set `SELUNE_MACOS_MEMORY`
and `SELUNE_MACOS_CPUS` to resize the VM.

## How it works

| Piece | What it does |
|---|---|
| `Containerfile`, target `tier2` | The shared Linux toolchain image built from [`toolchain.lock`](../toolchain.lock) (`toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`): MoonBit 1.0 RC3 (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`, `moonbitlang/x@0.5.10`), `bwrap 0.13.1`, Node `26.13.1`, Quint `0.35.0`, Z3 `5.5.0`, cvc5 `1.5.0`, Lean `4.36.0`, and Veil `2.0`. Where Linux AArch64 binary pins in `toolchain.lock` remain `NEEDS-RUN`, `scripts/install-locked-tools.sh` checks archive SHA-256 hashes only. |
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
Git from Debian backports. `doctor` warns about older versions, and fails them under
`--strict-tier 1` or `2`. On the Mac
itself, use Homebrew Git rather than the Git that ships with Xcode.

## Native macOS, without the VM

Tier 0 runs natively. Two caveats apply:

- The `./bin/selune` script needs bash 4 or later. Under the bash 3.2 that macOS ships, it fails on empty-array expansion under `set -u`. Run `brew install bash`.
- The MARS process stub (`libs/mars/cmd/proc_stub.c`) defines `_DARWIN_C_SOURCE`. Without it, `_POSIX_C_SOURCE` hides `mkdtemp` on macOS and the native MARS CLI does not build.
