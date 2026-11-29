---
title: Worktree Cells
type: entity
tags: cells, isolation, sandbox, git, quint, lean
sources: docs/ARCHITECTURE-INFRASTRUCTURE.md; CONTRACTS.md; docs/MARS.md
last_updated: 2026-11-28
---

## Overview

Worktree Cells (`libs/cells`, orchestrated by `libs/cells/runner/cells_ctl.py`) provide OS-isolated execution workspaces for concurrent agent edits and sandboxed validation. Each cell owns a private Git worktree and isolated object store, preventing untrusted candidate code from tampering with hub objects, neighboring cells, or coordinator state.

## Lifecycle and Isolation Guarantees

- **Private object separation**: Following Round-1 remediation (P0-09), cells use private object stores rather than writing directly to a shared common object directory; import and publication stay supervisor-owned.
- **Leased ownership and fencing**: Collectors fence lease versions in the cell registry before terminating processes or reclaiming workspaces (P1-02), and require positive proof of process termination before sealing or reclamation (P0-12).
- **Enforced validation boundaries**: Candidate validation jobs execute inside isolated sandboxes (`libs/validate`, Bubblewrap/resource limits) with enforced memory and timeout ceilings rather than running in the coordinator environment (P0-03).

## Formal Verification Evidence

- **Bounded model checking (measured)**: `quint verify spec/cell_lifecycle_test.qnt --backend veil --main cell_lifecycle_mc --state-constraints mcStateBound --invariants invAllSafety` explored **15,939,310 states in 48.613 seconds** with 0 violations (bounded to one stale-CAS refusal and cell version at most 6; see [[SelfImprovementMemory]] `veil-mc-state-explosion`).
- **Unbounded Lean 4 proofs (measured)**: `spec/cell_lifecycle_proofs.lean` certifies 8 cell safety properties and their conjunction parametrically over unbounded state, using only `propext`, `Classical.choice`, and `Quot.sound`.
- **Scenario and trace checks (measured)**: 6/6 Quint cell scenarios pass; ITF trace replay checks projected controller transitions against model steps.

## Related Pages

- Downstream landing: [[SpeculativeCommitQueue]], [[ReadSetSemanticReplay]].
- Architecture and contracts: [[SelunePlatform]], [[architecture-infrastructure]], [[contracts]], [[ThreeLevelAssurance]].
