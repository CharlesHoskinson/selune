---
title: Read-Set Semantic Replay
type: concept
tags: replay, queue, concurrency, semantic-edits, cache
sources: docs/ARCHITECTURE-INFRASTRUCTURE.md; CONTRACTS.md
last_updated: 2026-11-28
---

## Definition

Read-Set Semantic Replay allows [[SpeculativeCommitQueue]] to decide whether a candidate change validated against an older base commit can safely land on a newer head without full re-execution, by comparing the candidate's compiler-resolved dependency read set (`DefId`, `ApiHash`, `BodyHash`) against the definitions modified by intervening commits.

## Mechanics and Safety Invariants

- **Compiler-resolved identity only**: Edits and replay keys must use compiler-resolved package-qualified identities (`libs/identity`, `libs/facts`, `moon ide`) rather than raw identifier spellings, preventing cross-package text collisions (Round-1 P1-01).
- **Complete closure checking**: Replay verifies that no definition in the candidate's read set changed its `ApiHash` or relevant `BodyHash` between the validated base and current head, and refuses to substitute an altered closure after selection (P0-04).
- **Exact tree publication**: When replay succeeds or fresh validation completes, publication commits the exact validated Git tree ID via compare-and-swap rather than re-staging files in a shared checkout (P0-01).
- **Fail-safe fallback**: Whenever the read set overlaps an intervening change, compiler refresh fails, or closure provenance is incomplete, the queue falls back to full sandboxed re-validation inside a leased [[WorktreeCells]] slot.

## Related Pages

- Built on: [[ContentAddressedIdentity]], [[NonUpgradableEvidence]].
- Implemented in: [[SpeculativeCommitQueue]], [[WorktreeCells]], [[SelunePlatform]].
- Primary sources: [[architecture-infrastructure]], [[contracts]].
