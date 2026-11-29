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
- window: 24h
- evidence: path:toolchain.lock@87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41
