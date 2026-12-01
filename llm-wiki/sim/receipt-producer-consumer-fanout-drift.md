---
id: receipt-producer-consumer-fanout-drift
root_cause: Regenerating verification receipts updates producer JSON files independently from downstream MARS evidence pins, libs/silverfire_cat registries and presets, and site/silverfire-cat exports while native Warden only checks code_pin lines
opened: 2026-12-01
aliases: 
---
# receipt-producer-consumer-fanout-drift

Evidence: docs/warden/WARDEN-LOG.md:625,973,1218-1247, libs/warden/checks.mbt:759-812, libs/silverfire_cat/errors_evidence.mbt:990,1077, and libs/silverfire_cat/presets.mbt:817-818 (independent process audit PROC-06 and SIM-9; 4x session recurrence across Ticks 30, 53, 70, and 71 including a 2-minute second-write race condition)

## A1 | date=2026-12-01 | audit=warden-ticks-0-81-process-audit | lane=warden-cleanup | model=selune-maintainer | state=proposed | recorded=2026-12-01T16:06 | written_at=2026-12-01T16:06 | commit=220af05
- edit: Add a check-only receipt publisher mode, a single deterministic propagator updating MARS evidence pins, silverfire_cat registry and presets, and site exports in one staged step, a native libs/warden cross-repo receipt-digest check, and a stale-consumer regression test
- why: Coupling receipt production with atomic downstream consumer synchronization and extending native Warden beyond code_pin parsing eliminates repeated cross-repo SHA-256 drift and write-race regressions
- predict: receipt_consumer_fanout_drift_count == 0
- observed: (pending)
- window: 24h
- owner: cleanup-wave-cell01-05
- due: 2026-12-04T16:00
