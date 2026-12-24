# Bootstrap Checks, Dependencies, and Gaps

Every command listed here maps to an existing CLI command in `./bin/selune`, a standard Linux utility, or a deterministic shell helper in `scripts/`. Nonexistent host operations are documented under Gaps rather than invented.

## 1. Helper scripts (zero Python, synced identically with Selune)

| Script | Mode | Purpose |
| --- | --- | --- |
| `scripts/bootstrap.sh` | `plan` (default), `status`, `up`, `teardown` | Single entrypoint orchestrating preflight, DB load, cell provisioning, and journaled teardown |
| `scripts/preflight.sh` | Read-only JSON | Disk governor STOP, `/` and `/mnt/d` capacity, `/mnt/d` filesystem and SQLite WAL probe, RAM/CPU admission, RC3 toolchain and Tier 1/2 dependency matrix |
| `scripts/db_preflight.sh` | Read-only + optional hydrate/lease | Dreamscape 16 GiB ramdisk kernel verification, v0.3 cutover detection, Dreamscape/DBOS/Cells SQLite `quick_check` (or `--deep`), active workspace hydration, lead recall lease |
| `scripts/launch_cells.sh` | Idempotent provisioning | Hub creation (`init-hub`), `CELL_ROLE=queue` seed, `create-batch`, `registry.db` probe, Cell 1 canary `cells run --no-submit`, staggered brief generation |
| `scripts/teardown.sh` | `--dry-run` default, `--apply` | Journal-verified teardown: stops recorded Warden timer, abandons/reclaims cells, runs `reconcile` and `metrics`, checks open scratch handles, deletes only verified `${RUN:?}` and `${SCRATCH_DIR:?}` |

## 2. Dependency verification matrix

All probes run with `LC_ALL=C`, `GOTOOLCHAIN=local`, and `TMPDIR` pointed at RAM scratch from an empty working directory so shims (`elan`, `go`) never download files onto `/`.

| ID | Class | Probe | Expected authority | Blocking |
| --- | --- | --- | --- | --- |
| `disk-stop` | Required | `test ! -e "$XDG_RUNTIME_DIR/disk-governor/STOP"` | Absent | Always |
| `disk-root` | Required | `df -BG /` | `>= 50` GiB free (`no-root-write` below `100` GiB) | Always |
| `disk-work` | Required | `mountpoint -q /mnt/d` and `df -BG /mnt/d` | Mounted, `>= 100` GiB free | Always |
| `moonbit-rc3` | Required | `moonc -v`, `moon version`, `realpath "$(command -v moon)"` inside `$MOON_HOME` | `toolchain.lock` (`moonc` and `moon` exact strings) | Always |
| `vendor-pins` | On-demand | `./bin/selune setup-vendor --verify-only` | Exit `0` when optional syntax checkouts are present | On-demand |
| `doctor-tier1` | Required | `./bin/selune doctor --strict-tier 1` | Exit `0` | Always |
| `core-bins` | Required | `sqlite3`, `jq`, `git`, `bwrap`, `systemd-run`, `node`, `clang` or `cc` | Present on `PATH` | Always |
| `tokopt-gate` | Required (when `workflowskills` present) | `python3 ~/workflowskills/plugins/tokenoptimizer/skills/tokenoptimizer/scripts/checks.py` | Exit `0` | When present |
| `skill-parity` | Advisory | `readlink -f` across `~/.claude/skills`, `~/.agents/skills`, `~/.gemini/skills`, `~/.grok/skills` | Same canonical target for `bootstrap` and `tokenoptimizer` | Advisory |
| `tier2-formal` | On-demand | `quint --version`, `lean --version`, `z3 --version`, `cvc5 --version`, `drwatt --version`, `jasminc -version`, `easycrypt --version` | Present when declared in `gameplan.json` | On-demand |
| `dbos-go` | On-demand | `GOTOOLCHAIN=local go version` | `>= 1.26` when building `libs/dbos` | On-demand |
| `fleet-tools` | Advisory | `herdr --version`, `graphify` skill presence | Present | Advisory |

## 3. Evidence vocabulary mapping

| Probe outcome | Evidence word |
| --- | --- |
| Matches expected version, hash, or exit `0` | `passed` |
| Version/hash mismatch, missing required tool, corrupt DB, or STOP active | `failed` |
| Missing on-demand/advisory tool, unmounted ramdisk (`OWNER_ACTION_REQUIRED`), or unsupported FS for hydration | `unsupported` |
| Command exceeded deadline | `timeout` |
| Probe binary crashed or refused to run | `tool-error` |
| Not probed or skipped without error | `unknown` |

Dependency checks never emit `proved`.

## 4. Toolchain detection (before Warden Tick 0)

| File in target | Language for `./bin/selune init --lang` |
| --- | --- |
| `moon.mod` | `moonbit` |
| `Cargo.toml` | `rust` |
| `package.json` | `typescript` |
| `go.mod` | `go` |
| `pyproject.toml` or `setup.py` | `python` |

Never create a repo-root `moon.work`; Selune uses per-module workspaces. Finish adapter initialization before taking Warden Tick 0 so the checkout stays clean (`host.dirty_count == 0`).

## 5. Known gaps (never invented)

| Missing capability | Closest real command | Effect on bootstrap |
| --- | --- | --- |
| Non-root `mount(2)` for 16 GiB `tmpfs` (`noswap`) | `./bin/selune dreamscape setup --size-gib 16 --mount /mnt/ai-scratch --dry-run --json` (`mode=plan_only`, `owner_action_required=true`) | Prints owner mount command, records ramdisk `unsupported`, routes ordinary temp scratch to `/tmp/bootstrap-tmp/<run-id>`, skips tmpfs DB hydration |
| Non-root `umount(2)` | `./bin/selune dreamscape teardown --mount /mnt/ai-scratch --json` | Teardown prints owner unmount command; never calls `sudo` or lazy `umount -l` |
| `cells create` write-grant flag | Disjoint `write_paths` in `gameplan.json`, linted by `gameplan_lint.sh`, native `coordinator lint --plan-only --json "$plan"` (pre-arming) and live `coordinator lint --json "$plan" --tick0-receipt "$receipt" --tick0-report "$report" --repo-root DIR`, plus `fleet_live_check.sh` | Enforced before worker dispatch; bare `bootstrap` provisions cells and holds dispatch |
| Per-cell custom memory flag on `cells create-batch` | Fixed `SandboxPolicy::default()` (`4096` MiB, `CPUQuota=200%`, `TasksMax=256`) | Admission uses the fixed 4 GiB / 2 CPU-equivalent policy (`10` cells max on Odin) |
| Live `cells` worker process launcher | `cells run --no-submit` for sandboxed verification + in-session subagents / `herdr-lanes` for model workers | No extra herdr tabs opened; workers run staggered `1 -> 3 -> remaining` |
