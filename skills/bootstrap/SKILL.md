---
name: bootstrap
description: Use when starting work from a fresh session and a ready multi-cell environment is needed. Asks only for the cell count and the task or repository, then runs preflight, loads the coordinator and warden skills, arms the Warden, plans Dreamscape, prepares the target, creates cells, builds the environment, and prints a ready report with teardown.
---

# Bootstrap

Take a fresh session to a ready multi-cell working environment. Ask two questions, then do every step in order and check each one. Stop at the first failed check and report that step's command, exit code, and next step. Do not invent a command that does not exist; list it as a gap instead. Detail and gaps: [checks and gaps](references/checks-and-gaps.md). Ready report form: [ready report](references/ready-report.md).

Set these names once and reuse them in every later step. Set `TARGET` from the step 1 answer: the repository path as-is, `$RUN/target` for a URL, or `$SELUNE_ROOT` for a task sentence. For a URL, step 4 clones into `$RUN/target` first, and no Warden command runs until that checkout exists on disk.

```bash
SELUNE_ROOT="$(pwd)"                 # directory that holds ./bin/selune
SELUNE_BIN="$SELUNE_ROOT/bin/selune" # absolute path; timers do not inherit this cwd
RUN_ID="bootstrap-$(date +%Y%m%d-%H%M%S)"
RUN="$HOME/.cache/selune-bootstrap/$RUN_ID"   # outside every checkout
TARGET="<from step 1>"               # repository path, $RUN/target, or $SELUNE_ROOT
CELLS_ROOT="$RUN/cells"              # hub and worktrees for this run
MOUNT="/mnt/ai-scratch"              # Dreamscape mount, if the host has one
WARDEN_LOG="$RUN/warden/WARDEN-LOG.md"
mkdir -p "$RUN/warden"
```

## 1. Ask two things only

Ask only: (1) how many cells, and (2) the task or repository to work on, given as a path, a URL, or one sentence. Ask nothing else in this skill. Infer the rest in step 8 and say what was inferred.

Offer a default cell count from the machine. Admission uses the actual sandbox policy in `libs/cells` (`SandboxPolicy::default()`, checked in `libs/cells/cells_wbtest.mbt`): each cell gets `MemoryMax=4096M`, `MemorySwapMax=512M`, `TasksMax=256`, and `CPUQuota=200%`. So one cell needs 4096 MiB of available memory and 2 CPU equivalents (200 percent of one CPU), not one thread:

```bash
nproc
free -m
CPUS="$(nproc)"
AVAIL_MIB="$(free -m | awk 'NR==2 {print $7}')"
BY_MEM=$(( AVAIL_MIB / 4096 ))
BY_CPU=$(( CPUS * 100 / 200 ))
MAX_CELLS="$BY_MEM"; [ "$BY_CPU" -lt "$MAX_CELLS" ] && MAX_CELLS="$BY_CPU"
echo "cpus=$CPUS avail_mib=$AVAIL_MIB by_mem=$BY_MEM by_cpu=$BY_CPU max_cells=$MAX_CELLS"
```

Offer `MAX_CELLS` as the default, or a smaller count the user names. Refuse a count above `MAX_CELLS` and say why: at `4096` MiB and `CPUQuota=200%` per cell, the machine holds at most `MAX_CELLS` cells by the tighter of memory and CPU. Refuse a count below 1. If `MAX_CELLS` is 0, refuse every count and say the machine has under 4096 MiB available or under 2 CPU equivalents.

## 2. Preflight

Run each check and stop on the first failure:

```bash
df -h /
df -i /
test ! -e "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/disk-governor/STOP" && echo "STOP flag: absent"
./bin/selune doctor
./bin/selune doctor --strict-tier 1
```

Check: `df -h /` shows more than 60 GiB free, the STOP flag is absent, and `./bin/selune doctor --strict-tier 1` exits 0. Tier 1 is required, because cells need a C compiler, SQLite, Node, and `bwrap`. If a required tier is not ready, stop and print the doctor output's own next steps. Do not fix the machine inside this skill. Tier 2 is not a preflight gate; step 8 records a formal check as skipped when Tier 2 tools are absent.

## 3. Load the coordinator and warden skills

Load the skill named `coordinator` and the skill named `warden` by name, so this works in every agent CLI this repository supports. State what each owns before continuing. The `coordinator` owns the typed plan, disjoint write grants, wave order, backfill, receipts, and the final audit. The `warden` owns the read-only watch, the baseline tick, the 5-minute ticks, and the gate, and it writes only its append-only log. If the target is MoonBit code, also load the skill named `moonbit`. If the task changes a requirement chain, also load the skill named `spec`.

## 4. Clone first if needed, then start the Warden and record the baseline

For a URL target, clone first and take the baseline only when the checkout exists. For a path target, check that the path exists. For a task sentence, `TARGET` is `$SELUNE_ROOT`, which already exists. Run no Warden command before this check passes:

```bash
case "$TARGET" in "$RUN/target") git clone <url> "$RUN/target" ;; esac   # URL only; a path is used as-is
test -d "$TARGET" && git -C "$TARGET" rev-parse HEAD
```

Check: `test -d` exits 0 and `rev-parse HEAD` prints one commit id for a repository target. If the clone fails or the path is absent, stop here; a baseline taken before the checkout exists measures the wrong tree.

Run the baseline before any cell exists, in a capped scope, always pointed at the requested target. Without `--root` and `--log`, the Warden defaults to the Selûne checkout and `docs/warden/WARDEN-LOG.md`, so pass both on every Warden command in this skill. Set `WSCOPE=project` when `TARGET` is not the Selûne tree, and `WSCOPE=all` when it is:

```bash
systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G --working-directory="$SELUNE_ROOT" -- "$SELUNE_BIN" warden init --root "$TARGET" --log "$WARDEN_LOG" --session "$RUN_ID"
systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G --working-directory="$SELUNE_ROOT" -- "$SELUNE_BIN" warden tick --root "$TARGET" --log "$WARDEN_LOG" --scope "$WSCOPE" --json --append > "$RUN/warden/tick0.json"
jq -e '.gate_pass == true and .counts.critical == 0 and .counts.high == 0' "$RUN/warden/tick0.json"
"$SELUNE_BIN" warden status --root "$TARGET" --log "$WARDEN_LOG"
"$SELUNE_BIN" warden gate --root "$TARGET" --scope "$WSCOPE"
```

Check: `tick0.json` exists, its `gate_pass` is true, `counts.critical` and `counts.high` are both 0, and `warden gate` exits 0 on the same target and scope. The baseline uses `--append`, so its tick is recorded in `$WARDEN_LOG` and the first recurring tick is tick 2, not a second tick 1. A red baseline is a finding to fix, not a fleet to arm, so stop here and arm no recurring tick. Build `tick0-receipt.json` beside the plan in step 6 with schema `selune-coordinator-tick0/2`, and copy `gate_pass`, `counts.critical` as `critical`, `counts.high` as `high`, and `scope` from this report. Never write the tick report inside a checkout, because a dirty tree fails the coordinator lint.

Only after a green baseline, record and arm the recurring 5-minute tick, and record its unit so teardown can remove it. Give the timer a first trigger as well as a repeat: `--on-active` fires once after arming even though the service has never run, and `--on-unit-active` repeats after each run. A timer with only `--on-unit-active` has no first trigger and lists `NEXT=-`. Call the Selûne executable by its absolute path `$SELUNE_BIN`, with an explicit `--root` and an explicit working directory, because a transient service starts in the home directory and does not inherit this shell's directory or relative paths:

```bash
WARDEN_TIMER="selune-warden-$RUN_ID"
echo "$WARDEN_TIMER" > "$RUN/warden/timer-unit.txt"
systemd-run --user --unit="$WARDEN_TIMER" --on-active=5min --on-unit-active=5min --timer-property=AccuracySec=1min --working-directory="$SELUNE_ROOT" -p MemoryMax=8G -p MemorySwapMax=2G -- "$SELUNE_BIN" warden tick --root "$TARGET" --log "$WARDEN_LOG" --scope "$WSCOPE" --json --append
systemctl --user list-timers "$WARDEN_TIMER.timer" --no-pager
systemctl --user show "$WARDEN_TIMER.service" -p WorkingDirectory -p ExecStart --no-pager
```

Check: `list-timers` shows a real `NEXT` time for `$WARDEN_TIMER.timer` (not `-`), and `show` names `$SELUNE_ROOT` as the working directory and `$SELUNE_BIN` in `ExecStart` with `--root "$TARGET"`. Teardown stops both units by the recorded name in `timer-unit.txt` and they are gone. If `systemd-run` timers are not available on the host, record the timer as skipped in the ready report and keep ticking by hand every 5 minutes; do not claim a recurring tick exists.

## 5. Launch Dreamscape and verify it

Dreamscape `setup` and `teardown` are plan-only: they print a verified plan and run no host `mount` or `umount` call. Say this to the user.

```bash
./bin/selune dreamscape setup --size-gib 16 --mount "$MOUNT" --json
./bin/selune dreamscape status --mount "$MOUNT" --json
df -h "$MOUNT"
```

Check: `setup` exits 3 with `OWNER_ACTION_REQUIRED` when the host mount still needs the owner, and that exit is the plan-only result, not a failure. Then `dreamscape status --json` reports the mount state, and `df -h "$MOUNT"` shows a `tmpfs` at that exact mount point with the planned size. A parent filesystem in the `df` output proves no mount. State the memory budget in the ready report: the planned size in GiB comes out of host RAM while the mount lives. State the teardown now: flush or checkpoint first, then `./bin/selune dreamscape teardown --mount "$MOUNT" --json`, then the host owner removes the mount. If no live mount exists, record Dreamscape as planned, not mounted, and put scratch under `$RUN` instead. Do not claim a mount that `df` does not show.

## 6. Prepare the target

For a repository path or URL, the checkout already exists from step 4 (a URL was cloned there, a path is used as-is). Detect its toolchain:

```bash
test -d "$TARGET" && git -C "$TARGET" status --short --branch
ls "$TARGET"/moon.mod "$TARGET"/Cargo.toml "$TARGET"/package.json "$TARGET"/go.mod 2>/dev/null
git -C "$TARGET" rev-parse HEAD
```

Check: the toolchain files that exist name the language, with no error hidden. Map the language to an adapter that exists: `moonbit`, `rust`, `typescript`, `python`, or `go`. If the target has no `.selune/adapter-config.json`, run `./bin/selune init --target "$TARGET" --lang <lang> --agent all` and check that the file then exists. If it already exists, skip `init` and say so.

For a task sentence, create the change folder skeleton in the working repository:

```bash
mkdir -p "openspec/changes/<slug>/specs"
```

Check: the folder holds `proposal.md`, `design.md`, `tasks.md`, and `specs/`. Write the three files from the task sentence, one short section each.

For both target forms, create the typed coordinator plan before any cell runs. A separate worktree is isolation only; it is not a write grant. The grant is the typed `write_paths` array on each `cells[]` and `tasks[]` entry in `gameplan.json` (schema `skills/coordinator/assets/gameplan.schema.json`):

```bash
./bin/selune coordinator init --run-id "$RUN_ID" > "$RUN/gameplan.json"
cp skills/coordinator/assets/GAMEPLAN-TEMPLATE.md "$RUN/GAMEPLAN.md"
jq -e . "$RUN/gameplan.json"
```

Fill the plan before step 7: one planned cell slot per asked cell, each with a non-empty `write_paths` list and `memory_cap_mb` 4096; one task per cell with the same `write_paths`. Partition the writable paths of the target so no path, and no parent of a path, is granted to two cells; give shared manifests to one owner only and put read-only trees in `frozen_paths`. For a task sentence, grant each cell its own change-folder subtree. If the paths cannot be partitioned, queue the extra cells and create fewer; do not overlap grants. Add the Tick-0 receipt from step 4, the host budget from steps 1 and 2, pin both files with `sha256sum`, and check them: `skills/coordinator/scripts/gameplan_lint.sh "$RUN/GAMEPLAN.md" "$RUN/gameplan.json"` and `./bin/selune coordinator lint --json "$(cat "$RUN/gameplan.json")"` (native lint takes JSON text, not a path). Stop if either lint fails or if a grant overlaps. Detail: [checks and gaps](references/checks-and-gaps.md).

## 7. Create the cells

Create one hub, seed it with the target base, and only then create the batch. The `init-hub` command creates an empty bare hub at `$CELLS_ROOT/hub.git` with no target commit, so `create-batch` on an unseeded hub fails with `invalid reference` and can leave active cell records. Import the base locally and verify it before any create:

```bash
BASE="$(git -C "$TARGET" rev-parse HEAD)"
./bin/selune cells --root "$CELLS_ROOT" init-hub --max-cells "$CELLS"
CELL_ROLE=queue git -C "$TARGET" push "$CELLS_ROOT/hub.git" "HEAD:refs/heads/main"
test "$(git -C "$CELLS_ROOT/hub.git" rev-parse refs/heads/main)" = "$BASE"
./bin/selune cells --root "$CELLS_ROOT" create-batch --base "$BASE" --prefix bootstrap- --count "$CELLS"
./bin/selune cells --root "$CELLS_ROOT" list
./bin/selune cells --root "$CELLS_ROOT" metrics
```

The push uses `CELL_ROLE=queue`, the only role the hub reference-transaction hook allows on `refs/heads/main`. Check: the hub `refs/heads/main` equals `BASE`, `list` shows exactly `$CELLS` cells each in its own path under `$CELLS_ROOT/cells`, and `metrics` agrees. Record the real cell ids against the planned grants from step 6 in the ready report.

If `create-batch` exits non-zero, recover before any retry: run the teardown loop in the Teardown section for every cell id that `list` shows for this run, then `reconcile` and `metrics`, and stop. Do not retry `create-batch` on a hub that still holds active cells from the failed batch, because admission will refuse it. Run work in a cell only through `./bin/selune cells --root "$CELLS_ROOT" run --cell <id> -- <cmd>`, which enforces the 4096 MiB and `CPUQuota=200%` cap, the task limit, and sibling isolation. There is no shared-build-cache flag. Pass `--golden-build <dir>` to `create-batch` to seed each cell build from one first build instead.

## 8. Build the environment

Run vendor pins first, then the first check and test build in cell 1, each in a capped scope. Keep the cell ready for later work: the default `cells run` submits the cell when the command ends, so pass `--no-submit` for every initial check and test:

```bash
./bin/selune setup-vendor --verify-only
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- ./bin/selune cells --root "$CELLS_ROOT" run --no-submit --cell <cell-1> -- moon check --frozen --deny-warn
./bin/selune cells --root "$CELLS_ROOT" list
```

Check: `setup-vendor --verify-only` exits 0. If it fails, run `./bin/selune setup-vendor` once and re-run `--verify-only`. The check build must exit 0, and `list` still shows cell 1 in `running` state with no candidate, not `submitted`. A `running` cell after `--no-submit` is the retained ready cell; submit it only when its work is done. Then run the target test command the same way with `--no-submit`: `./bin/selune test <lib>` for a Selûne library, or the toolchain test command inside `cells run --no-submit`. Infer the proof need from files that exist and ask nothing more. A `.mbtp` file, `proof_enabled` in `moon.pkg`, an `obligations.mars` file, a `.qnt` file, or a `.lean` file means formal work is needed. If so, run `./bin/selune prove <pkg>` and `./bin/selune mars check <obligations.mars> --fresh` in a capped scope. If Tier 2 tools are absent, record those runs as skipped, with the doctor line that shows it. State every inference in the ready report.

## 9. Print the ready report

Print one report. Name the cell count, each cell id and path, and each cell write grant and memory cap. Name the Warden state, with baseline verdict, tick path, and log path. Name the Dreamscape state, with mounted or plan-only, size, and mount path. Name what was built and its exit codes, what was skipped and why, and the teardown command below. Use the form in [the ready report reference](references/ready-report.md). Use only the status words `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, and `tool-error`. A step that did not run is not a pass.

## Teardown

Run this one block for this run only. It reads the cell ids and the Warden timer from this run's own state, so it holds no placeholder id:

```bash
if [ -f "$RUN/warden/timer-unit.txt" ]; then WARDEN_TIMER="$(cat "$RUN/warden/timer-unit.txt")"; systemctl --user stop "$WARDEN_TIMER.timer" "$WARDEN_TIMER.service" || true; systemctl --user list-timers "$WARDEN_TIMER.timer" --no-pager || echo "warden timer removed: $WARDEN_TIMER.timer"; fi
for id in $(./bin/selune cells --root "$CELLS_ROOT" list | jq -r '.[] | select(.state=="created" or .state=="running") | .cell'); do
  ./bin/selune cells --root "$CELLS_ROOT" abandon --cell "$id" || true
  ./bin/selune cells --root "$CELLS_ROOT" reclaim --cell "$id"
done
for id in $(./bin/selune cells --root "$CELLS_ROOT" list | jq -r '.[] | select(.state=="submitted") | .cell'); do
  ./bin/selune cells --root "$CELLS_ROOT" reclaim --cell "$id"
done
./bin/selune cells --root "$CELLS_ROOT" reconcile
./bin/selune cells --root "$CELLS_ROOT" metrics
systemctl --user list-units --all --no-pager | grep -F "$CELLS_ROOT" | awk '{print $1}' | while read -r u; do systemctl --user stop "$u" || true; done
./bin/selune dreamscape teardown --mount "$MOUNT" --json
./bin/selune warden status --root "$TARGET" --log "$WARDEN_LOG"
git -C "$CELLS_ROOT/hub.git" worktree list
git -C "$TARGET" worktree list
systemctl --user list-units --all --no-pager | grep -F "$CELLS_ROOT" || echo "no run units"
mountpoint -q "$MOUNT" && echo "mount still present: $MOUNT" || echo "no mount at $MOUNT"
du -sh "$RUN"
rm -rf "${RUN:?}"
test ! -e "$RUN" && echo "run removed: $RUN"
```

Check: `metrics` shows 0 cells in `created`, `running`, and `submitted`. Both `worktree list` outputs show no cell worktree under `$CELLS_ROOT/cells`. No unit that names `$CELLS_ROOT` remains. The Warden timer and service named in `timer-unit.txt` are stopped and no longer listed. No mount at `$MOUNT` remains beyond what existed before step 5. A `created` or `running` cell goes `abandon` then `reclaim`; a `submitted` cell rejects `abandon` and goes straight to `reclaim`, so the second loop handles it. The `list` output still names reclaimed cells as history, so judge live cells from `metrics`, not from `list` alone. The host owner removes a live `tmpfs` mount, because `dreamscape teardown` is plan-only. Report the space freed by the `rm` line from the `du` output.
