---
id: shell-errexit-swallowed-test-failures
root_cause: Calling test_single_lib inside a Bash if condition disables errexit so a failing moon test falls through to a trailing optional-target if block that returns 0, masking failing library suites as passed
opened: 2026-12-01
aliases: 
---
# shell-errexit-swallowed-test-failures

Evidence: bin/selune:281-292,347-369 and .github/workflows/ci.yml:52-53 (independent process audit PROC-01 CRITICAL; in CI 11 of 44 library suites failed yet ./bin/selune test printed 44 passed, 0 failed and exited 0; read-only stub probe exiting 23 per child also counted 44 passes and exited 0)

## A1 | date=2026-12-01 | audit=warden-ticks-0-81-process-audit | lane=cli-tooling | model=selune-maintainer | state=proposed | recorded=2026-12-01T16:06 | written_at=2026-12-01T16:06 | commit=220af05
- edit: Explicitly check cd and every run_scoped moon test exit status inside test_single_lib in bin/selune across native, wasm-gc, and js targets, propagate nonzero status cleanly, and add a shell regression test with a failing stub child
- why: Propagating every child test failure explicitly instead of relying on Bash errexit inside an if condition guarantees aggregate test runs fail closed and never emit false green summaries
- predict: aggregate_runner_swallowed_failures == 0
- observed: (pending)
- window: 24h
- owner: cleanup-wave-cell08
- due: 2026-12-04T16:00
