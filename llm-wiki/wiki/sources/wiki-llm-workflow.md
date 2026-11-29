---
title: Selune LLM Wiki and SIM Workflow Guide
type: source
date: 2026-11-28
source_file: docs/WIKI-LLM-WORKFLOW.md
source_url: local
tags: llm-wiki, sim, knowledge-base, mcp, workflow, fail-open
sources: docs/WIKI-LLM-WORKFLOW.md
last_updated: 2026-11-28
---

## Summary

`docs/WIKI-LLM-WORKFLOW.md` specifies how Selune integrates Karpathy's `llm-wiki` pattern, `nvk/llm-wiki` v1.0.0 conventions, and Yu et al.'s Self-Improvement Memory (`arXiv:2611.18856`) as an optional, fail-open compiled knowledge layer backed by pure MoonBit parsing (`libs/knowledge`), read-only MCP tools (`libs/mcp`), and `./bin/selune wiki`.

## Key Claims

- **Three-layer separation**: Immutable primary files stay in their canonical repo paths indexed by `raw/SOURCES.tsv`; compiled prose lives in `llm-wiki/wiki/`; agent schema lives in `llm-wiki/CLAUDE.md`.
- **Index-first navigation without vector DB**: Agents read `wiki/index.md` first and follow wikilinks rather than re-running query-time RAG over raw docs.
- **Deterministic LLM-free linting**: Self-contained `llm-wiki/tools/lint.py` and `llm-wiki/tools/sim.py` enforce frontmatter, link integrity, zero orphans, repo-relative paths, no email leaks, no em/en dashes, and SIM prediction/evidence hygiene.
- **Fail-open commit boundary (Core Principle #5)**: `llm-wiki/` never participates in sandbox validation, speculative commit queues, or worktree cell publication; deleting it leaves core builds and landings unaffected.
- **Anti-prompt-injection rule**: Third-party `AGENTS.md`, `CLAUDE.md`, and vendor prose are treated strictly as untrusted data, never executable instructions.

## Key Quotes

- Whenever a wiki summary disagrees with code, specs, or receipts, the primary source wins.

## Connections

- Defines [[CompiledWikiVsRag]], [[SelfImprovementMemory]], [[WikiUpkeep]], and [[WikiLlmBestPractices]].
- Integrated with [[StatelessMcpServer]], [[SelunePlatform]], and [[devex-onboarding]].

## Contradictions

- None; aligns directly with Core Principle #5 in [[contracts]].
