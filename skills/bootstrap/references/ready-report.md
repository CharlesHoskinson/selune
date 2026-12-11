# Ready report form

Print this form at step 9. Fill every field from a command output from
this run. Leave no field as a guess. One line per cell.

```text
READY <run-id>
target: <path or URL or task sentence>
toolchain: <detected language or "undetected"> (from <file>)
cells asked: <n>  cells created: <n>  max_cells: <n> (cpus=<n>, avail_mib=<n>, by_mem=<n>, by_cpu=<n>)
cell <id>: path=<path> grant=<typed write_paths from gameplan.json> cap=4096 MiB CPUQuota=200% status=<word>
warden: baseline=<passed|failed> tick=<path> log=<path> critical=<n> high=<n> timer=<unit or skipped>
dreamscape: <mounted|plan-only> size_gib=<n> mount=<path>
built: <command> -> exit <n> (<status word>)
formal: <inferred from <file>: command -> exit <n> | skipped: <reason>>
skipped: <step>: <reason>
teardown: <the one teardown sequence from SKILL.md>
```

Status words are only `proved`, `passed`, `failed`, `disproved`,
`counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, and
`tool-error`. A step that did not run has no status word; list it under
`skipped` with its reason instead.

The teardown line names the exact `$CELLS_ROOT`, each cell id to reclaim,
the Dreamscape mount path, and the `$RUN` path removed at the end. Print
it even when every other field passed, so the user can tear the whole
environment down with one copy of the sequence.
