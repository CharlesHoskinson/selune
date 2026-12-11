# Bootstrap checks and gaps

This sheet holds the detail that does not fit in `SKILL.md`. Every command
here exists in `./bin/selune --help`, in a subcommand help, or is a plain
shell command. A command that does not exist is listed under Gaps, and the
skill step uses the closest existing command instead.

## Command inventory used by the skill

| Step | Command | Check that it worked |
| --- | --- | --- |
| 1 | `nproc`, `free -m` | Both print a number; `MAX_CELLS` is computed from them |
| 2 | `df -h /`, `df -i /` | More than 60 GiB free; inode use is below the host STOP line |
| 2 | `test ! -e "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/disk-governor/STOP"` | Exit 0 means the STOP flag is absent |
| 2 | `./bin/selune doctor`, `./bin/selune doctor --strict-tier 1` | Exit 0 at Tier 1; the doctor prints its own next steps on failure |
| 4 | `./bin/selune warden init --root <target> --log $RUN/warden/WARDEN-LOG.md --session <name>` | Log is created at the run path if absent and the session brief prints; without `--root`/`--log` the Warden defaults to the Selûne checkout |
| 4 | `./bin/selune warden tick --root <target> --log <log> --scope <all\|project> --json` | JSON has `gate_pass`, `counts.critical`, `counts.high`, and `scope` fields for that target |
| 4 | `./bin/selune warden status --root <target> --log <log>`, `./bin/selune warden gate --root <target> --scope <scope>` | Status prints the target tick header; gate exits 0 only on a green target baseline |
| 4 | `git clone <url> $RUN/target` (URL only), then `test -d $TARGET` | Checkout exists before any Warden command; a baseline on a not-yet-cloned path measures the wrong tree |
| 4 | `systemd-run --user --unit selune-warden-<run-id> --on-active=5min --on-unit-active=5min --working-directory=$SELUNE_ROOT ... $SELUNE_BIN warden tick --root $TARGET ... --json --append`; `systemctl --user list-timers`; `systemctl --user show <unit>.service -p WorkingDirectory -p ExecStart` | Timer lists a real `NEXT` (not `-`); the service working directory is `$SELUNE_ROOT` and `ExecStart` is the absolute `$SELUNE_BIN` with `--root $TARGET`. Armed only after a green baseline; the recorded base name in `$RUN/warden/timer-unit.txt` lets teardown stop both `.timer` and `.service` |
| 5 | `./bin/selune dreamscape setup --size-gib N --mount PATH --json` | Exit 3 with `OWNER_ACTION_REQUIRED` when the host mount needs the owner; it runs no host mount call |
| 5 | `./bin/selune dreamscape status --mount PATH --json`, `df -h PATH` | A live `tmpfs` at that exact mount point proves the mount; a parent filesystem or the plan alone does not |
| 5 | `./bin/selune dreamscape teardown --mount PATH --json` | Exit 3 with `OWNER_ACTION_REQUIRED` when a mount is registered; it runs no host umount call |
| 6 | `git clone`, `git -C <target> status`, `git -C <target> rev-parse HEAD` | HEAD prints one 40-hex commit id |
| 6 | `./bin/selune init --target <dir> --lang <lang> --agent all` | `.selune/adapter-config.json` exists in the target after the run |
| 6 | `./bin/selune coordinator init --run-id <id>` | Prints one JSON gameplan to stdout; redirect it to a file |
| 6 | `skills/coordinator/scripts/gameplan_lint.sh GAMEPLAN.md gameplan.json` | Prints no `GAMEPLAN_LINT=FAIL` line |
| 6 | `./bin/selune coordinator lint --json "$(cat gameplan.json)"` | Prints `{"ok":true,...}`; the value is JSON text, not a file path |
| 7 | `./bin/selune cells --root <root> init-hub --max-cells N` | Exit 0; empty bare hub exists at `<root>/hub.git` with no target commit yet |
| 7 | `CELL_ROLE=queue git -C <target> push <root>/hub.git HEAD:refs/heads/main`; `git -C <root>/hub.git rev-parse refs/heads/main` | Hub `refs/heads/main` equals the target `HEAD`; `queue` is the only role the hub hook allows on that ref. An unseeded `create-batch` fails with `invalid reference` |
| 7 | `./bin/selune cells --root <root> create-batch --base <base> --prefix <p> --count N` | Exit 0; one worktree per cell is created. On failure, reclaim every cell `list` shows for the run, then `reconcile`, and stop; do not retry over active cells |
| 7 | `./bin/selune cells --root <root> list`, `... metrics` | `list` count equals the asked count and `metrics` agrees |
| 7 | `./bin/selune cells --root <root> run --no-submit --cell <id> -- <cmd>` | Command runs under the cell cap and sibling isolation, and the cell stays `running` with no candidate. The default without `--no-submit` submits the cell |
| 8 | `./bin/selune setup-vendor --verify-only` | Exit 0 means vendor pins match `toolchain.lock` |
| 8 | `./bin/selune test <lib>`, `moon check`, `moon test` inside `cells run` | Exit 0 and the test count covers the intended tests |
| 8 | `./bin/selune prove <pkg>`, `./bin/selune mars check <file> --fresh` | Exit 0; run only when step 8 infers a proof need |
| 9 | `./bin/selune warden gate --strict`, `./bin/selune hygiene` | Exit 0 before a freeze or handoff, not at bootstrap time |
| End | Teardown block in `SKILL.md`: stop the recorded Warden timer, loop `abandon` then `reclaim` over `created`/`running` ids from `list`, `reclaim` over `submitted` ids, then `reconcile` and `metrics` | `metrics` shows 0 `created`, 0 `running`, and 0 `submitted`; the block holds no placeholder id and reads only this run's state |
| End | `git -C <root>/hub.git worktree list`, `git -C <target> worktree list`, `systemctl --user list-units`, `mountpoint -q <mount>` | No cell worktree, no unit for the run id, and no new mount remains |

Aliases that also work: `./bin/selune ramdisk` and `./bin/selune context`
for `dreamscape`, `./bin/selune coord` for `coordinator`, and
`./bin/selune watch` for `warden`. The skill uses the long names.

## Cell count rule

The sandbox default in `libs/cells` (`SandboxPolicy::default()`) is
`MemoryMax=4096M`, `MemorySwapMax=512M`, `TasksMax=256`, and
`CPUQuota=200%`. So admission is the tighter of memory and CPU:
`BY_MEM = available MiB / 4096` and `BY_CPU = CPUs * 100 / 200`
(one cell uses 2 CPU equivalents), and `MAX_CELLS` is the smaller
value. It is a planning rule, not a `cells` flag. The `create-batch`
command takes `--count`, `--base`, `--prefix`, `--golden-build`, and
`--lease-ms` only.

## Typed write grants

A cell worktree is isolation only. The grant is the typed
`write_paths` array on each `cells[]` and `tasks[]` entry of the
coordinator `gameplan.json` (schema
`skills/coordinator/assets/gameplan.schema.json`, with
`memory_cap_mb` 4096 per cell). Before any cell runs, for both target
forms: give each planned cell a non-empty `write_paths` list, give its
task the same list, grant no path or parent of a path to two cells,
give shared manifests to one owner, and put read-only trees in
`frozen_paths`. For a repository, partition its writable top-level
paths; for a task sentence, grant each cell its own
`openspec/changes/<slug>/` subtree. Check the filled plan with
`gameplan_lint.sh` and `coordinator lint --json "$(cat gameplan.json)"`,
and stop on any overlap or lint failure. If the paths cannot be
partitioned, create fewer cells and queue the rest.

## Toolchain detection

| File in target | Language for `./bin/selune init --lang` |
| --- | --- |
| `moon.mod` | `moonbit` |
| `Cargo.toml` | `rust` |
| `package.json` | `typescript` |
| `go.mod` | `go` |
| `pyproject.toml` or `setup.py` | `python` |

The adapters in the table exist under `plugins/language-adapters/`. If
two files exist, the file for the code under change wins. If none exists,
do not run `init`; record the target as undetected and say so in the
report. For a MoonBit target, also check for `moon.work`. Do not create a
repo-root `moon.work`; cells use per-module workspaces.

## Proof inference

Infer a proof need only from a file that exists in the target:
`.mbtp` contract, `proof_enabled` in `moon.pkg`, `obligations.mars`,
`.qnt` model, or `.lean` proof. State the file that triggered the
inference. If no such file exists, record the formal step as skipped
because the target has no proof surface. If such a file exists but Tier 2
tools are absent, record the formal step as skipped because the solver or
prover is absent, and quote the doctor line. Never record a skipped proof
as `proved`.

## Gaps

These commands do not exist. The skill does not invent them.

| Missing command | Closest existing command | Effect on the skill |
| --- | --- | --- |
| `dreamscape` mount or launch that runs host `mount(2)` | `dreamscape setup --json` (plan-only), `dreamscape status --json`, `df -h` | Step 5 can plan and verify a mount, but the host owner creates it. Without a live mount, scratch stays under `$RUN`. |
| `dreamscape teardown` that runs host `umount(2)` | `dreamscape teardown --json` (plan-only) | Teardown lists the host owner mount removal as a manual last line. |
| `cells create` flag for a write grant | Typed `write_paths` in the coordinator plan (step 6), checked by `gameplan_lint.sh` and native lint before step 7 | Step 6 assigns disjoint typed grants for both target forms before any cell runs. A worktree alone is not a grant, and no `cells` flag sets one. |
| `cells` shared build cache flag | `create-batch --golden-build <dir>` copy-on-write seeding | Step 7 seeds each cell from one first build. Cells do not share one live `_build` directory. |
| `cells` per-cell memory flag on `create` or `create-batch` | Fixed sandbox default 4096 MiB in `libs/cells`; `cells run --tasks-max` for task count | Step 1 uses the fixed 4 GiB rule. A cell memory cap other than 4096 MiB cannot be asked for at create time. |
| One `bootstrap` command in `./bin/selune` | This skill, step by step | Each step is checked by hand or by the host agent. No single exit code covers the whole run. |
| `coordinator lint --json <file>` with a file path | `coordinator lint --json "$(cat gameplan.json)"` or `gameplan_lint.sh` | Step 6 passes JSON text to native lint. A path argument is parsed as JSON and fails. |
| Warden start as a daemon command | `warden init`, `warden tick --json`, and a `systemd-run` transient timer (`--on-active` plus `--on-unit-active`, absolute `$SELUNE_BIN`, explicit `--root` and `--working-directory`) for the 5-minute loop | Step 4 records the baseline tick, then arms that timer only on a green baseline. Teardown stops its `.timer` and `.service` by the recorded name. |

## Failure handling

Stop at the first failed check. Report the step number, the exact
command, its exit code, and one output line. Report the doctor, lint, or
tick output's own next step when one prints. Do not mark a later step as
done when an earlier step failed. A cell batch that creates fewer cells
than asked is a failure of step 7, not a smaller ready fleet.
