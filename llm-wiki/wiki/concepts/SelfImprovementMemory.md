---
title: Self-Improvement Memory (SIM)
type: concept
tags: sim, memory, audits, predictions, workflow, governance
sources: docs/WIKI-LLM-WORKFLOW.md; docs/TOOLCHAIN-FACTS.md; design/DESIGN.md
last_updated: 2026-11-28
---

## Definition

Self-Improvement Memory (SIM), grounded in Yu et al. (`arXiv:2611.18856`), is a structured failure-and-remediation memory stored under `llm-wiki/sim/` and summarized in `llm-wiki/SIM.md`. Rather than writing unstructured postmortems that agents forget or repeat, SIM groups every remediation attempt under its recurring root cause and enforces pre-deployment predictions, verifiable deployment evidence, and post-audit observations.

## Lifecycle Mechanics

1. **Read before changing**: Agents read `llm-wiki/SIM.md` before modifying manifests, proof bounds, design tokens, or metric surfaces so prior failures are never repeated.
2. **One file per root cause (max 60 lines)**: Each `sim/<id>.md` records `id`, `root_cause`, `opened`, `aliases`, and numbered attempts (`A1`, `A2`, ...). Identical root causes merge without losing attempt history.
3. **Predict before deploy**: Every attempt declares `- predict: <metric> <op> <value>` registered in `sim/metrics.json` (backed by repo-portable stdlib collectors in `llm-wiki/tools/sim_collectors/selune_metrics.py`).
4. **Verifiable evidence**: Every deployed attempt pins `- evidence: path:<repo-rel>@<sha256>` (or `commit:`/`unit:`/`ledger:`) verified by `sim.py lint`.
5. **Audit-gated observation**: Audits listed in `sim/AUDITS.tsv` require observations on all prior deployed attempts; two consecutive `met` windows advance an entry's status to `fixed`.

## Active Selune SIM Entries

- `moon-mod-manifest-syntax`: MoonBit 1.0 RC1 DSL migration (`moon.mod` + `moon.work` vs legacy `.json` manifests; see [[toolchain-facts]]).
- `veil-mc-state-explosion`: Bounded `mcStateBound` explicit-state check (15,939,310 states, measured) paired with unbounded Lean 4 proofs (see [[WorktreeCells]]).
- `wcag-contrast-drift`: Design Language v2 contrast audit across 162/162 pairs (measured; see [[design-system]]).
- `stale-metric-drift`: Preventing pre-remediation counts and old toolchain pins from leaking across docs and UI (see [[NonUpgradableEvidence]]).

## Related Pages

- Workflow and upkeep: [[CompiledWikiVsRag]], [[WikiUpkeep]], [[WikiLlmBestPractices]].
- Primary source: [[wiki-llm-workflow]].
