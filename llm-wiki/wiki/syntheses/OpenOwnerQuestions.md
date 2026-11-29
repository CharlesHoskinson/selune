---
title: Open Owner Questions and Deferred Decisions
type: synthesis
tags: open-questions, governance, verification, benchmarks, release
sources: CONTRACTS.md; mars-next/SUMMARY.md; games/selunecraft/PLAYTEST-REPORT.md; docs/MARS.md
last_updated: 2026-11-29
---

## Summary

This synthesis tracks open architectural, verification, and release questions that remain explicitly unresolved in Selune's primary sources so agents never invent silent assumptions or upgrade incomplete evidence.

## Open Formal Verification Gaps

1. **`selune_commit_queue` implementation refinement (measured gap)**: `mars-next/SUMMARY.md` records 7 closed model proofs and 1 open implementation refinement obligation (1/18 requirement coverage, IR SHA-256 `e9e3cefa`). Decision needed on whether closing the implementation refinement row is a hard gate for the first public tag or tracked as an explicitly disclosed `OWED` item under [[ThreeLevelAssurance]].
2. **`token_escrow` owed journal obligations (measured gap)**: 3 journal obligations remain `OWED` alongside 4 model proofs and 1 implementation proof in [[mars-next-summary]]. Confirm target release milestone for discharging these 3 rows.
3. **Machine-integer overflow proofs in LedgerFlow**: Round-1 audit noted 2 overflow goals timing out under the machine-integer prelude in `beta-app/ledgerflow` (P0-16). Confirm whether checked saturating/error-returning posting wrappers fully replace raw arithmetic across all public entrypoints before tagging [[LedgerFlow]].

## Open Benchmark and Infrastructure Questions

4. **Live multi-host fleet benchmarks**: Round-1 audit confirmed 1,000,000 virtual DST schedules reproduce checksum `5500458998222363781` (measured), while fleet throughput and operating costs remain modeled/simulated. Confirm whether a real multi-host benchmark run (for example on `loki` and `huginn`) is scheduled before publishing cost claims (see [[NonUpgradableEvidence]]).
5. **Adversarial sandbox and external MCP conformance**: Round-1 audit ran benign Bubblewrap checks and two-replica MCP lookup tests, leaving full adversarial escape suites and an independent third-party MCP `2026-07-28` client harness outside executed checks (see [[WorktreeCells]], [[StatelessMcpServer]]).

## Open Showcase Priorities

6. **SeluneCraft upgrade sequencing**: [[selunecraft-playtest-report]] ranks 10 visual and gameplay upgrades led by P0 translucent glass, `eyeInWater` camera tint/fog, and BFS emissive lighting. Confirm which P0 items ship in the initial public demo versus post-launch iterations (see [[SeluneCraft]]).

## Related Pages

- Current status: [[WorkstreamStatus]], [[overview]].
- Governance and workflow: [[MarsObligationCompiler]], [[WikiLlmBestPractices]].
