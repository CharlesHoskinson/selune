# Offline DBOS workflow plans

`libs/dbos` (`hoskinson/selune_dbos`) is built with MoonBit 1.0 RC3 (`v1.0.0-rc3+59b6157b9`, `preferred_target = "native"`). From the repo root, pass an operation, suite, source identifier, and fresh run identifier:

```bash
./bin/selune dbos plan verify queue "$(git rev-parse HEAD)" trial_1
```

This prints a JSON plan without starting workers. The four arguments (`KIND SUITE REVISION RUN_ID`) identify the operation, library, source revision, and run. Supported operations are `test LIB`, `verify dbos|queue|coordinator|ramdisk`, and `dreamscape status`. A revision is supplied by the caller. A commit ID describes committed source only. A plan supplies no evidence that a checkout matches its identifier or that a test has run.

The first call builds the local MoonBit executable. No Go host, SQLite database, scheduler, agenda service, or message delivery is included. The library (`adapter.mbt`) classifies reported results separately from workflow completion using Selûne's exact evidence vocabulary (`passed`, `failed`, `cancelled`, `tool-error`, `unknown`), never upgrading workflow completion into `passed` or `proved` on its own.

## Bootstrap and Dreamscape integration

Session startup in [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md) (see [`skills/bootstrap/references/databases.md`](../../skills/bootstrap/references/databases.md) and [`libs/ramdisk/README.md`](../ramdisk/README.md)) treats DBOS as **observe-only**:

- `bootstrap` records `agenda-dbos.service` state and runs read-only SQLite probes (`mode=ro`, `PRAGMA quick_check`) on existing `~/.local/share/dreamscape/dbos/*.sqlite` files without creating files, touching the service, or calling mutating wrappers.
- On MoonBit 1.0 RC3, `./bin/selune dbos` exposes `dbos plan` only. `bootstrap` pairs observe-only DBOS checks with the 16 GiB Dreamscape ramdisk preflight, the Dreamscape v0.3 cutover guard (`format_version.v030.marker`), and read-only SQLite probes across Dreamscape workspaces and `$CELLS_ROOT/registry.db`.
