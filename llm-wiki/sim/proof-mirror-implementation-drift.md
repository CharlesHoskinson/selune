---
id: proof-mirror-implementation-drift
root_cause: Maintaining separate proof mirror files apart from production packages allows optimization edits to drift ahead of proved models
opened: 2026-12-01
aliases: 
---
# proof-mirror-implementation-drift

Demonstrated cleanly in libs/cardano_ledger/kernels/ (proof_enabled = true under moon.work discharging 14/14 moon prove directly)

## A1 | date=2026-12-01 | audit=v030-zero-drift-kernels | lane=cardano-kernels | model=selune-maintainer | state=deployed | recorded=2026-12-01T07:42 | deployed_at=2026-12-01T07:42 | written_at=2026-12-01T07:42 | commit=d7f5d8f
- edit: Moved verified ledger transition kernels into direct proof_enabled = true subpackage libs/cardano_ledger/kernels/ imported by production code under MoonBit moon.work
- why: Proving the exact imported kernel subpackage eliminates model-versus-implementation duplication and guarantees zero drift between proofs and shipped code
- predict: proof_mirror_drift_count == 0
- observed: 2026-12-01T07:42 | met | proof_mirror_drift_count=0 | libs/cardano_ledger/kernels/ builds cleanly with proof_enabled = true under moon.work and discharges 14/14 moon prove contracts directly with 0 mirror drift | written_at=2026-12-01T07:42 | uncommitted_prediction=true | src llm-wiki/sim/observations/2026-12-01-warden-cag-milestones.txt
- recheck: 2026-12-03T12:56:00Z | met | proof_mirror_drift_count=0 | window 2026-12-02T12:44:00Z..2026-12-03T12:56:00Z | streak=2 | written_at=2026-12-03T12:56:00Z | src llm-wiki/sim/observations/2026-12-03-v040-release.txt
- window: 24h
- evidence: path:libs/cardano_ledger/kernels/moon.pkg@4c101234ff3b8c290853b7332e06fba85c21443c3c8f8d6877fbcc1a23ee640a
