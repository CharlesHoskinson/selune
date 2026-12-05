# macOS `sandbox-exec` Backend (HostOS OS Switch)

Selûne's isolated execution plane uses **bubblewrap (`bwrap`)** on Linux. macOS has no
bubblewrap, no cgroup v2, and no user namespaces, so `libs/cells` ships a **host OS
switch** that selects the native macOS sandbox backend — **Seatbelt
(`/usr/bin/sandbox-exec`)** — with the same hermetic audit gate.

## Where the switch lives

| Piece | File | Linux (`HostOS::Linux`, default) | macOS (`HostOS::Darwin`) |
|---|---|---|---|
| OS enum | `libs/cells/types.mbt` | `HostOS::Linux` | `HostOS::Darwin` (`"darwin"` wire string) |
| Sandbox argv builders | `libs/cells/commands.mbt` | `systemd-run --user --scope` + `bwrap --unshare-all` + `prlimit` | delegates to `libs/cells/mac_sandbox.mbt` |
| Seatbelt backend | `libs/cells/mac_sandbox.mbt` | — | `/usr/bin/sandbox-exec -p <profile>` + `/usr/bin/env -i` |
| Hermetic audit | `verify_sandbox_argv_hermetic` | bwrap flags (`--unshare-all`, `--clearenv`, ...) | profile invariants (`(deny default)`, `(deny network*)`, env `-i`, `LC_ALL=C`, `TZ=UTC`, no credential allows) |
| Host detection | `libs/cells/cmd/sys_native.mbt` (`cells_host_os`) | compile-time `__linux__` | compile-time `__APPLE__`; `SELUNE_HOST_OS=darwin` forces the backend for argv inspection |
| Manager wiring | `libs/cells/cmd/manager.mbt` | cgroup gate, `kill_cell_cgroup` | supervisor spawn gate (`cgroup_observed=false`), `CELL_ID=` env-marker kill/observe |
| Cow seeding | `build_cow_seed_args` | `cp --reflink=auto -a` | `/bin/cp -c -a` (APFS `clonefile(2)`; absolute path so a PATH-resolved GNU `cp` cannot shadow BSD `cp`) |

## Seatbelt profile shape (generated per cell)

The profile is pure MoonBit string building (`build_macos_sandbox_profile`) and follows
Seatbelt's **last-matching-rule-wins** semantics, in this order:

```lisp
(version 1)
(deny default)                         ; base: deny everything
(allow process-fork)
(allow sysctl-read)
(allow file-read-metadata)
(allow file-read*)                      ; REQUIRED: dyld's shared-cache read is not
                                       ; covered by subpath filters; restricting reads
                                       ; by subpath aborts every exec on macOS.
(allow file-write-data (literal "/dev/null"))
(allow file-ioctl (literal "/dev/null"))
(deny file-read* (subpath "/Users"))    ; user data volumes hidden ...
(deny file-read* (subpath "/home"))
(deny file-read* (subpath "/Volumes"))
(deny file-read* (subpath "/private/var"))
(deny file-read* (subpath "/private/tmp"))
(deny file-read* (subpath "/tmp"))
(deny file-read* (subpath "/etc/master.passwd"))
(deny file-write* (subpath "/Users"))   ; ... for reads AND writes
... (per-cell rules, in order) ...
(allow file-read* (subpath "<hub.git>"))         ; hub read-only
(deny file-read* (subpath "<hub.git>/worktrees")) ; hide sibling worktrees
(allow file-read* (subpath "<hub.git>/worktrees/<cell_id>"))
(allow file-read* (subpath "<cells_root>→<cell>")) ; re-allow own cell
(deny file-read* (subpath "<cell>/held_out_tests")) ; Gap L5 hide (AFTER cell allow)
(allow file-write* (subpath "<cell>"))              ; writes confined to cell + own worktree
(allow file-write* (subpath "<hub.git>/worktrees/<cell_id>"))
(deny file-write* (subpath "<cell>/held_out_tests"))
(allow process-exec (subpath "/usr/bin"))           ; exec allowlist (stricter than bwrap)
... system prefixes, MOON_HOME/bin, cell-built artifacts ...
(deny network*)                            ; no network (all classes)
```

Because `/tmp`, `/var`, `/etc` are symlinks to `/private/...` on macOS and subpath filters
match the canonical path, the builder emits both variants for every rule path.

## Cleared-environment parity

bwrap's `--clearenv` + `--setenv` is emulated by exec'ing through `/usr/bin/env -i`:

```
/usr/bin/sandbox-exec -p <profile> /usr/bin/env -i \
  PATH=<moon_home>/bin:/usr/bin:/bin HOME=<cell>/.cell_home TMPDIR=<cell>/.cell_tmp \
  GIT_OBJECT_DIRECTORY=<cell>/.cell_objects GIT_ALTERNATE_OBJECT_DIRECTORIES=<hub>/objects \
  LC_ALL=C TZ=UTC GIT_NO_LAZY_FETCH=1 CELL_ID=<id> CELL_ROLE=agent \
  [ /bin/sh -c 'ulimit -n 1024; ulimit -f 2097152; ulimit -c 0; exec "$@"' sandbox ] \
  <inner command...>
```

The optional `/bin/sh` wrapper is the `prlimit` analogue (`RLIMIT_NOFILE`, `RLIMIT_FSIZE`
in 512-byte blocks, `RLIMIT_CORE=0`). Exit codes and stdout/stderr propagate unchanged.

## Process supervision without cgroups

* **Spawn gate:** Linux keeps a cell in `created` until the cgroup exists
  (`supervisor_cgroup_observed`); Darwin transitions immediately after spawn with
  `cgroup_observed=false` and reason `supervisor_darwin_sandbox_started`.
* **Observe:** `observe_cell_cgroup` scans `ps eww -axo pid=,command=` for the sandbox
  `CELL_ID=<id>` environment marker. An empty scan for a `running` cell that was never
  observed alive maps to `ConfirmedAbsent` (indistinguishable from "not started yet" on
  macOS), so the W7.3/W5.2 startup-grace proof still protects starting cells; a failed
  scan is an `ObservationError` (fail-closed, never a confirmed-dead upgrade).
* **Kill:** `kill_cell_processes` SIGKILLs every process carrying the marker (the
  `cgroup.kill` analogue); the supervised child pid is killed directly by the supervisor.

## Documented macOS deviations (no kernel equivalent)

| Linux feature | macOS status |
|---|---|
| `MemoryMax` / `MemorySwapMax` / `TasksMax` / `CPUQuota` (cgroup v2) | **not enforced** (accepted deviation; rlimits below are enforced) |
| `RLIMIT_AS` (`--as=`) | not enforceable (`ulimit -v` unsupported on Darwin) |
| UTS hostname remap (`--hostname cell-sandbox`) | real hostname kept (no UTS namespaces) |
| user/UID remap (`--uid`/`--gid`) | not applicable (sandbox runs as the invoking user) |
| cgroup-verified death before reclaim | best-effort `CELL_ID` marker scan, fail-closed `ObservationError` |
| delegate `libs/validate/cmd` runner | still bwrap/Linux-only (`use_validate_runner`); the built-in validation sandbox switches backends |
| `libs/cli/cmd` facts pipeline (`run_moon_in_bwrap_checked`, `git_sandbox.mbt`) | still bwrap/Linux-only (fail-closed per P0-03): `agentic` snapshot extraction, adapter validation, and their Gap tests abort fail-closed on macOS pending a Seatbelt port of that sandbox (separate from `libs/cells`) |

The audit (`verify_sandbox_argv_hermetic`) enforces the same invariants on both backends:
default-deny profile, network denied, cleared env with `LC_ALL=C`/`TZ=UTC`, no secret env
keys, no credential-path allows, absolute `/usr/bin/sandbox-exec` entrypoint.

## Verified on

macOS 27 (arm64, APFS): filesystem isolation (writes confined to cell + own worktree,
`/Users`, `/tmp`, `/private/var` unreadable/unwritable), held-out tests hidden from
agents but readable by validators, sibling worktrees and sibling cells hidden, exec
restricted to the allowlist, network denied (curl blocked), rlimits enforced
(`ulimit -n 1024`, `-c 0`, `-f` 1 GiB), exit codes preserved. All 47 `libs/cells`
native tests pass on macOS; Linux behavior is byte-identical to the previous bwrap
pipeline (the switch defaults to `HostOS::Linux`).
