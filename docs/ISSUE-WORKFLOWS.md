# Contributor and release checks

## Choose the checks for a change

From a checkout, use `./bin/selune doctor --strict-tier 1` to check the native build tier against [`toolchain.lock`](../toolchain.lock) (`toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`). Select 0 for portable work or 2 for formal tools. On Linux x86-64 or AArch64, install pinned tools with [`scripts/install-locked-tools.sh`](../scripts/install-locked-tools.sh) (`moonbit`, `z3`, `cvc5`, `clang`). Doctor checks the C compiler by linking a libc program and checks SQLite separately. A version string alone cannot satisfy the native requirement. The vendor count refers to extra external checkouts. A contributor running the portable Silverfire tests does not need to fetch them.

On a host with an immutable system configuration, inspect the [Containerfile](../Containerfile) and build the appropriate target with `podman build -f Containerfile --target tier1 .` or `--target tier2`. Check the resulting environment against the current lock with doctor. The container build and a successful host sandbox preflight are separate checks.

Run `./bin/selune checklist origin/master` (invoking `scripts/contributor-checklist.sh`; top-level `./bin/selune help` lists the primary commands) to list relevant commands with the readiness of each tier. It considers committed, staged, unstaged and new files. A clean contributor comparison is not a release verdict.

| Change | Local checks |
| --- | --- |
| Portable Silverfire | Run `./bin/selune test --portable silverfire_mt` for wasm-gc and js. These tests cover the portable implementation. Run native integration tests separately. |
| Agentic CLI or cells | Run `moon check` from `beta-app/ledgerflow` first to populate its pinned dependency. Build the native CLI, then run `./bin/selune agentic self-test` and `bash scripts/test-dependency-watch.sh`. |
| Wiki or SIM | Run `./bin/selune wiki lint` and `./bin/selune wiki sim lint`. The history workflow uses the pull request base or the previous master commit as its baseline. |
| Claims, contracts or formal tooling | Run fresh MARS checks (`./bin/selune mars check <file> --fresh` via `mars1 1.1.0`, accepting `mars 1.0` and `mars 1.1`) and applicable proof jobs (`./bin/selune prove`, `./bin/selune verify-lean`, `./bin/selune formal <probe\|dogfood\|verify\|cbmc>`). Keep the recorded evidence level unchanged unless the corresponding checks actually ran. |
| Toolchain updates or DBOS planning | Run `./bin/selune update <scan\|candidate\|vet\|pin\|hold\|freshness\|validate-receipt>` for receipt-bound lock updates (`./bin/selune help` lists the first six verbs; `validate-receipt` is documented in `./bin/selune update --help`), and `./bin/selune dbos plan KIND SUITE REVISION RUN_ID` (`test LIB`, `verify dbos\|queue\|coordinator\|ramdisk`, `dreamscape status`) for offline workflow planning without starting workers. |
| Any change | Run `git diff --check`, `./bin/selune mbti-refresh --check`, and `./bin/selune hygiene`; inspect generated interfaces and scope formatting to files you own. A workspace-wide `moon fmt` can rewrite unmodified dependencies. |

For an existing checkout, `./bin/selune warden gate --since origin/master` compares the current tree to a temporary checkout of that ancestor using the same Warden binary. It returns JSON with introduced, existing, resolved and host findings. Only new critical or high findings fail the comparison. Add `--strict` to include new medium findings. Always run the full gate for a release. A changed evidence string counts as a new finding except for the timestamps in generated interface checks. File timestamps, local branches and host load can vary.

## Watch a function while editing it

Use a different agent identifier for each independent editing session. Run from the project checkout. Use the installed Selûne executable if the project is external.

```bash
export SELUNE_WATCH_AGENT=pricing-review
./bin/selune agentic watch --def display_price --revision HEAD
./bin/selune agentic watch-check
./bin/selune agentic watch-dismiss
./bin/selune agentic watch-off
```

The initial watch records inferred direct dependencies at the selected revision. Add `--symbol total_price,tax` for explicit dependencies. Names must be unique, or supply exact logical IDs. One watch is active per agent per checkout. Starting another replaces it. Manual calls can pass `--name` instead of the environment variable.

Checks walk the first-parent history between the cursor and HEAD. Each warning identifies the commit, stable dependency ID, current name, change and whether the dependency was named or inferred. The cursor advances after a successful check. Dismiss advances it without printing warnings. The hook emits no source diff. The Claude and Codex PreToolUse hooks check all tools, including MCP validation, when the identifier is set in the agent process. Set `SELUNE_BIN` for an external installation. The native CLI also checks before validation and includes any remaining warnings in its response.

The check reads indexed revisions. For commits made outside Selûne, run `./bin/selune agentic publish --revision SHA` for each missing revision in order. If the branch history is rewritten, restart the watch at the desired base. No watch changes a plan, read set or commit decision.

## Distinguish project and hub publication

Read the project `status` and `revision` first. When the project has committed and the hub is configured, inspect `cell_landed`, `cell_reclaimed` and `cell_sync_status`. For `reconciliation_required`, inspect the reported cell and hub before retrying synchronization. Do not reapply the project edit. For `maintenance_required`, the hub landed but the mapping or cleanup needs attention. Conflicts with another clone must be resolved explicitly. If `project_sync_status` is `recovery_required`, restore access to the project and retry `commit` with the same candidate ID. Recovery completes the project journal. Check `cell_sync_status` on the returned receipt. The retry never publishes a second project commit or automatically resolves a hub conflict.

Recovery checks a queue journal against Git and the original candidate IDs. If it reports an invalid journal or inconsistent receipt, stop writes to that hub. Preserve the database, WAL, receipts and Git refs together. Compare the merge parents and tree against the receipt. Restore the matching journal and receipt from a checked backup before running non-dry reconciliation. If no matching backup exists, leave the hub offline for manual review.

## Review native build evidence

```bash
./bin/selune check-ct-digest --list-scope
./bin/selune hygiene --ct-report --revision v0.7.0
./bin/selune hygiene --ct-report --revision HEAD --harness-digests /path/to/digests.json
```

The report reads Git blobs at a single commit (`v0.7.0` is the latest platform release tag from `2026-12-12`; `HEAD` on `master` is on MoonBit 1.0 RC3). It checks each ledger pin, complete toolchain lock, source manifest and, when supplied, the digest of the independently built test harness. The digest file is a JSON object keyed by `aarch64` or `x86_64` with values of the form `sha256:<64 lowercase hex digits>`. Never use the receipt itself as the independent measurement. Missing binary evidence stays unknown. A digest mismatch takes precedence and marks the receipt historical. The command does not run timing tests, change receipt status or replace hygiene.

Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

Start with the [Jasmin build guide](JASMIN-BUILD.md). For Jasmin, `make repro` in `libs/crypto_jasmin` requires strict byte parity across hosts. Inspect the per-target hashes in the receipt before drawing conclusions from a compiler version alone. The pinned x86-64 compiler reproduces the x86-64 manifest digest for the public P-256 point assembly. The committed assembly has the other host's digest. A successful local rebuild cannot establish parity across both hosts. Keep the strict gate closed until both machines have matching build inputs and fresh results.
