---
id: optimization-cell-mars-pin-drift
root_cause: Optimization cells that edit MARS-pinned cryptographic or ledger sources drift formal proof mirrors, invalidate MARS code_pin and evidence digests, and leave drop=0 vacuity gaps unless mirror sync is coupled to cell handoff
opened: 2026-12-01
aliases: 
---
# optimization-cell-mars-pin-drift

Evidence: docs/warden/WARDEN-LOG.md:19-34,49,159-185,570-576,1344-1364 (SIM-2; stale code_pins escalated 33 to 51 to 60 to 66 across Ticks 0 to 10, recurred with 22 code_pins and 8 evidence pins at Tick 27, and Tick 81 still flagged WD-DRIFT-001 on libs/crypto_field/mont.mbt plus 6 drop=0 MARS ledgers; extends proof-mirror-implementation-drift)

## A1 | date=2026-12-01 | audit=warden-ticks-0-81-process-audit | lane=mars-mirrors | model=selune-maintainer | state=proposed | recorded=2026-12-01T16:01 | written_at=2026-12-01T16:01 | commit=220af05
- edit: Require every optimization cell editing MARS-pinned files to declare proof-mirror impact, update proofs/ or direct proof_enabled kernel packages, add drop negative controls to the 6 drop=0 MARS ledgers, and synchronize all code_pin and evidence SHA-256 digests before handoff
- why: Coupling proof-mirror updates, drop negative-control coverage, and MARS digest re-sync directly to optimization cell completion prevents multi-wave drift cascades
- predict: optimization_cell_pin_drift_count == 0
- observed: (pending)
- window: 24h
- owner: cleanup-wave-cell05
- due: 2026-12-04T16:00
