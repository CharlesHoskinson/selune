---
id: veil-mc-state-explosion
root_cause: Unbounded explicit-state Veil BFS on cell_lifecycle_test.qnt exhausts memory without a finite state constraint
opened: 2026-11-28
aliases: 
---
# veil-mc-state-explosion

Running explicit-state Veil BFS without bounding stale-CAS refusals and monotonically increasing cell versions caused unbounded state-space growth while unbounded safety was already established parametrically in Lean 4.

## A0 | date=2026-11-28 | audit=round1-astra-audit | lane=formal-proofs | model=gpt-6.2-sol-high | state=deployed | recorded=2026-11-28T15:10 | deployed_at=2026-11-28T15:10 | written_at=2026-11-29T06:50 | commit=975e0a4 | backfilled=true | context=rev=975e0a4 round1-pre-bound
- edit: Ran explicit-state Veil BFS on cell_lifecycle_mc without bounding staleCasRefusals or cell version
- why: Baseline round-1 explicit-state model-checking attempt prior to adding finite mcStateBound
- predict: veil_mc_unbounded_oom == 0
- observed: 2026-11-28T15:35 | missed | veil_mc_unbounded_oom=1 | Unbounded explicit-state Veil BFS failed with state explosion (prior unbounded finding noted at audit/round1/SUMMARY.md:99 before A1 added mcStateBound) | written_at=2026-11-29T06:50 | backfilled=true | src llm-wiki/sim/observations/2026-11-28-backfill-veil-a0.txt
- window: 24h
- evidence: commit:975e0a4312be1575bf6b8ba5d9a525ff9a13ddeb:spec/cell_lifecycle_test.qnt

## A1 | date=2026-11-28 | audit=round1-astra-audit | lane=formal-proofs | model=gpt-6.2-sol-high | state=deployed | recorded=2026-11-28T15:50 | deployed_at=2026-11-28T15:50
- edit: Added mcStateBound constraint in spec/cell_lifecycle_test.qnt (at most 1 stale-CAS refusal and cell version <= 6) for bounded Veil BFS while keeping unbounded parametric Lean 4 proofs in spec/cell_lifecycle_proofs.lean
- why: Separating finite explicit-state model checking from unbounded Lean 4 kernel proofs eliminates BFS OOM and keeps claim boundaries honest
- predict: veil_mc_unbounded_oom == 0
- observed: 2026-11-28T16:05 | met | veil_mc_unbounded_oom=0 | Veil explored 15,939,310 states in 48.613s with 0 violations and prior unbounded finding was withdrawn | src audit/round1/SUMMARY.md
- recheck: 2026-11-28T17:15 | met | veil_mc_unbounded_oom=0 | window 2026-11-28T16:05..2026-11-28T17:15 | streak=2 | src llm-wiki/tools/sim_collectors/selune_metrics.py
- recheck: 2026-11-29T06:50 | met | veil_mc_unbounded_oom=0 | window 2026-11-28T16:05..2026-11-29T06:50 (same-window <24h) | streak=1 | written_at=2026-11-29T06:50 | src llm-wiki/sim/observations/2026-11-29-collect.txt
- recheck: 2026-11-30T19:58 | met | veil_mc_unbounded_oom=0 | window 2026-11-28T16:05..2026-11-29T16:05 | streak=2 | written_at=2026-11-30T19:58 | src llm-wiki/sim/observations/2026-11-30-collect.txt
- recheck: 2026-12-02T23:44:31.050698764Z | met | veil_mc_unbounded_oom=0 | window 2026-11-30T19:58:00Z..2026-12-01T19:58:00Z | streak=3 | written_at=2026-12-02T23:44:31.050698764Z | src llm-wiki/sim/observations/2026-12-02-collect.txt
- recheck: 2026-12-06T01:09:04.720091419Z | met | veil_mc_unbounded_oom=0 | window 2026-12-02T23:44:31.050698764Z..2026-12-03T23:44:31.050698764Z | streak=4 | written_at=2026-12-06T01:09:04.720091419Z | src llm-wiki/sim/observations/2026-12-06-collect.txt
- window: 24h
- evidence: path:spec/cell_lifecycle_test.qnt@de42d591844ffc25746828261b8405ca8a5d49c4129bde082e963b1d8b3e10be
- correction: 2026-11-28T16:05 2026-11-28T17:15 | historical 17:15 recheck streak=2 was same-window (<24h, true valid_streak=1) and cited deleted selune_metrics.py; 16:05 SUMMARY.md citation lacked metric key; preserved append-only and superseded by live bounded Veil BFS collector log
