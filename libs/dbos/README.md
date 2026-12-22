# Offline DBOS workflow plans

From the repo root, use a source identifier and a fresh run identifier.

```bash
./bin/selune dbos plan verify queue "$(git rev-parse HEAD)" trial_1
```

This prints a JSON plan. The four arguments identify the operation, library,
source revision and run. Use `test LIB`, `verify dbos|queue|coordinator|ramdisk`
or `dreamscape status`. A revision is supplied by the caller. A commit ID
describes committed source only. A plan supplies no evidence that a checkout
matches its identifier or that a test has run.

The first call builds the local MoonBit executable. No Go host, SQLite
database, scheduler, agenda service or message delivery is included.
The library classifies reported results separately from workflow completion.
