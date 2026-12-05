---
id: ci-host-portability-drift
root_cause: Tests and scripts that hardcode local workstation scratch or developer home paths, assume prebuilt worker binaries or locally installed formal tools, or swallow subshell failures pass locally while failing all 3 clean GitHub Actions CI jobs
opened: 2026-12-01
aliases: 
---
# ci-host-portability-drift

Evidence: .github/workflows/ci.yml and CI failure log (11 of 44 libraries failed in Job 1 due to hardcoded /mnt/ai-scratch in libs/queue/git_e2e and libs/ramdisk/tenant_store, hardcoded user-home solver/worker paths in libs/formal_bridge and libs/silverfire_mt, missing quint/lean/cvc5 and prebuilt selune_mcw, Ubuntu 26.04 bwrap/prlimit mismatch in libs/adapter, libs/cells, and libs/validate, masked by bin/selune cmd_test exit-0 bug; Job 2 hit 22 2-core SMT timeouts; Job 3 hit 30s cold-compile MCP stdio timeout)

## A1 | date=2026-12-01 | audit=warden-ticks-0-81-process-audit | lane=ci-portability | model=selune-maintainer | state=proposed | recorded=2026-12-01T16:01 | written_at=2026-12-01T16:01 | commit=220af05
- edit: Fix bin/selune cmd_test exit propagation, replace hardcoded /mnt/ai-scratch and user-home binary paths with TMPDIR/PATH/repo-relative resolution, provision quint/lean/cvc5 and prebuilt selune_mcw and agentic binaries in .github/workflows/ci.yml, resolve Ubuntu runner bwrap/prlimit handling, and tune 2-core SMT timeout budgets
- why: Eliminating workstation path assumptions, provisioning required formal and worker binaries in CI, fixing silent test-runner exit swallowing, and calibrating 2-core runner budgets ensures local green gates translate directly to green CI runs
- predict: ci_host_portability_failures == 0
- observed: (pending)
- window: 24h
- owner: cleanup-wave-cell02-03-08
- due: 2026-12-04T16:00
