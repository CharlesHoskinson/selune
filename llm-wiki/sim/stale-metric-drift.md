---
id: stale-metric-drift
root_cause: Pre-remediation toolchain versions, package counts, and unlabeled benchmark figures leak across docs and UI when copied by hand
opened: 2026-11-28
aliases: 
---
# stale-metric-drift

Round-1 audit P1-20 and P2-04 caught stale Quint 0.34.0 pins, outdated package counts, former project names, and unlabeled modeled benchmark numbers across README, docs, and site pages.

## A1 | date=2026-11-28 | audit=round1-astra-audit | lane=env-toolchain | model=gemini-4-neon-xhigh | state=deployed | recorded=2026-11-28T15:40 | deployed_at=2026-11-28T15:40
- edit: Made toolchain.lock the single version source for fetch-vendor.sh and doctor.sh, refreshed ToolchainDigest, and enforced explicit measured/modeled provenance labels in docs and llm-wiki
- why: Single-source pin lookup and mandatory provenance labels prevent hand-copied pre-remediation numbers from drifting across documentation
- predict: stale_metric_drift_count == 0
- observed: 2026-11-28T16:10 | met | stale_metric_drift_count=0 | Cross-doc audit confirmed updated ToolchainDigest, Quint 0.35.0, Z3 5.3.3, cvc5 1.4.2, and labeled benchmark metrics | src audit/round1/SUMMARY.md
- recheck: 2026-11-28T17:15 | met | stale_metric_drift_count=0 | window 2026-11-28T16:10..2026-11-28T17:15 | streak=2 | src llm-wiki/tools/sim_collectors/selune_metrics.py
- recheck: 2026-11-29T06:50 | missed | stale_metric_drift_count=8 | window 2026-11-28T16:10..2026-11-29T06:50 | streak=0 | written_at=2026-11-29T06:50 | src llm-wiki/sim/observations/2026-11-29-collect.txt
- window: 24h
- evidence: path:toolchain.lock@87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41
- correction: 2026-11-28T16:10 2026-11-28T17:15 | historical 17:15 recheck streak=2 was same-window (<24h, true valid_streak=1) and cited deleted selune_metrics.py; 16:10 SUMMARY.md citation lacked metric key; preserved append-only and superseded by live dynamic toolchain.lock and libs-count drift collector log
- evidence: commit:2b1c5094c5b0bc2f6bbe2daa5417420c302a41d3:toolchain.lock
