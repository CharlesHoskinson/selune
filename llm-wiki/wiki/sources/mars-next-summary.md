---
title: MARS Next Implementation Summary
type: source
date: 2026-11-28
source_file: mars-next/SUMMARY.md
source_url: local
tags: mars, verification, coverage, token-escrow, commit-queue
sources: mars-next/SUMMARY.md
last_updated: 2026-11-28
---

## Summary

`mars-next/SUMMARY.md` reports the concrete verification status of the MARS 1.0 reference implementation (`mars-next/tools/mars1/mars1.py`) across two flagship case studies (`token_escrow` and `selune_commit_queue`), recording exact row coverage, Lean proof counts, Quint IR digests, and regression suite outcomes.

## Key Claims

- **`token_escrow` case study (measured)**: Achieves 10/10 requirement coverage across 12 graph rows, with 4 model proofs, 1 implementation proof, 3 owed journal obligations, and pinned Quint IR SHA-256 prefix `b561d04a`.
- **`selune_commit_queue` case study (measured)**: Records 1/18 requirement coverage across 10 graph rows, with 7 model proofs, 1 open implementation refinement obligation, and pinned Quint IR SHA-256 prefix `e9e3cefa`.
- **Regression and checklist verification (measured)**: Passes 29/29 regression tests and 10/10 release-readiness checklist checks in the reference Python suite.
- **Explicit gap accounting**: Unproved implementation refinements and owed journal obligations remain visibly `OWED` in the graph instead of being collapsed into model-only passes.

## Key Quotes

- Model invariants close model-level rows; closing the corresponding program rows requires explicit implementation refinement proofs recorded against pinned IR digests.

## Connections

- Quantifies [[MarsObligationCompiler]] and [[ThreeLevelAssurance]] on [[SpeculativeCommitQueue]].
- Implements [[mars-1-0-spec]] and informs [[mars-guide]] and [[WorkstreamStatus]].

## Contradictions

- None within the reference implementation; serves as the exact differential oracle (`12/12` `token_escrow` + `10/10` `selune_commit_queue` row hashes) for native `libs/mars` Round-2 remediation.
