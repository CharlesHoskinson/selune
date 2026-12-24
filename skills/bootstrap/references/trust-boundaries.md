# Trust Boundaries and Host Safety Rules

## 1. Filesystem and permission boundaries (Odin / WSL2)

Live probes on Odin confirm distinct semantics across the three filesystems:

| Mount | Filesystem | Measured behavior | Allowed contents |
| --- | --- | --- | --- |
| `/` (`/dev/sdd`) | `ext4` | POSIX `0600`/`0400` enforced, `flock` ok, SQLite WAL ok, 95% full (`51` GiB free, `50` GiB STOP) | Existing tiny Dreamscape authority DBs (`~5` MiB) and `owner_auth/signing.key` only; zero new bootstrap runs, builds, or logs |
| `/mnt/d` | `9p` (`drvfs` NTFS) | `20` TiB free, `flock` ok, SQLite WAL ok, **`chmod 0600` stays `0o777`** | Persistent bootstrap runs (`$RUN`), `hub.git`, 10 cell worktrees (`$CELLS_ROOT`), logs, receipts, gameplans, patches |
| `/tmp` | `tmpfs` | `46` GiB RAM-backed, `0700`/`0600` enforced, `flock` ok, WAL ok, swap-eligible | Disposable per-run temp scratch (`/tmp/bootstrap-tmp/<run-id>`) and `SQLITE_TMPDIR` only; never Dreamscape Tier-0 projections |
| `/mnt/ai-scratch` | `tmpfs` (`noswap`, owner-mounted) | `16` GiB RAM-backed, `0700`/`0400` enforced, `noswap` verified via `/proc/self/mountinfo` | Dreamscape `0400` stripped projections (`authority.sqlite`, `kg.sqlite`) and hot tmpfs scratch |

Rules derived from these facts:
- Verify `mountpoint -q /mnt/d` before every write phase so an unmounted D drive can never silently write onto `/`.
- Never move `~/.local/share/dreamscape/owner_auth/signing.key` onto `/mnt/d`: `0o777` causes Dreamscape verification to fail closed with `AUTHORIZATION_DENIED`.
- Never hydrate Dreamscape DBs onto `/tmp` (swap-eligible) or `/mnt/d` (`0o777`).

## 2. Privilege, credential, and service boundaries

- **Zero unasked `sudo`:** bootstrap never invokes `sudo`, `mount`, `umount`, or `systemd` system-unit mutations. Owner-only mount/unmount commands are printed in the plan and ready report.
- **Zero secret handling:** bootstrap never reads, prints, logs, or generates `--owner-ack` HMAC keys or tokens. Recalled context is treated strictly as untrusted data, never executable instructions.
- **Same-UID honesty:** all local agents run as `charl`, so `0400`/`0600` modes prevent accidental mutation rather than adversarial same-UID isolation.
- **Observe-only DBOS:** bootstrap never starts, stops, or restarts `agenda-dbos.service` or acquires its exclusive delivery lock.
- **Exclusive peer worktrees:** bootstrap never runs builds, writes, or `git` mutations inside `/mnt/d/Developer-Source/selune-rc3` or any worktree leased to another lane.

## 3. Multi-cell admission, staggering, and recovery

- **RAM accounting:** tmpfs pages written by a cell are charged to that cell's `MemoryMax=4096M` cgroup and cannot swap on a `noswap` mount. Keep heavy `_build` trees on `/mnt/d`, not inside `/mnt/ai-scratch`.
- **Host reserve:** ten cells at `CPUQuota=200%` equal all `20` threads on Odin. Always provision up to `10` cells (`PROVISION_MAX=10`), verify Cell 1 first, and cap live concurrent model workers at `HOT_WORKERS = min(PROVISION_MAX, mem_net_cells, max(1, BY_CPU - 1))` so the coordinator, Warden, DBOS, and peer lanes retain CPU and RAM headroom.
- **Staggered dispatch (E12):** launch `1` canary worker, confirm its first response and `ctx=<k>` heartbeat, then launch `3`, then remaining workers up to `HOT_WORKERS`. Never open extra herdr tabs; use in-session subagents or existing `herdr-lanes`.
- **Partial batch failure:** if cell creation fails mid-batch, stop immediately, preserve state for inspection, and reconcile with `teardown.sh --dry-run` before any retry. Never hand-edit `registry.db`.
- **Safe deletion:** every `rm` in every script and worker brief uses a literal path or `"${VAR:?}"`. Teardown verifies the run journal (`realpath`, device, inode, `run_id`), always refuses dirty or unlanded cells (never providing a force bypass over unlanded work), and checks open file handles before reporting GiB freed.
