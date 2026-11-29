---
title: LLM Wiki and SIM Best Practices Synthesis
type: synthesis
tags: llm-wiki, sim, best-practices, karpathy, security, mcp
sources: docs/WIKI-LLM-WORKFLOW.md; CONTRACTS.md; docs/DEVEX-ONBOARDING.md
last_updated: 2026-11-28
---

## Overview

This synthesis distills the primary design rules from Karpathy's `llm-wiki` pattern (`gist 442a6bf555914893e9891c11519de94f`), `nvk/llm-wiki` v1.0.0, and Yu et al.'s Self-Improvement Memory (`arXiv:2611.18856`) as applied to Selune.

## Five Operational Pillars

1. **Immutable raw pointer boundary**: Never duplicate raw documents into `llm-wiki/raw/` and never mutate source files during wiki upkeep. Point to repo-relative files in `raw/SOURCES.tsv` and `source_file` frontmatter so primary code and specifications remain the sole ground truth (see [[wiki-llm-workflow]]).
2. **Index-first compilation over query-time RAG**: Compile cross-file architecture, specs, audits, and playtests into concise `sources/`, `entities/`, `concepts/`, and `syntheses/` pages. Agents read `wiki/index.md` first and follow wikilinks, avoiding vector-DB maintenance and repeated raw-chunk synthesis (see [[CompiledWikiVsRag]]).
3. **Deterministic, LLM-free verification**: Bundle the pure-MoonBit `llm-wiki/tools/mbt/` suite (invoked via `./bin/selune wiki lint` and `./bin/selune wiki sim`) so structural quality (frontmatter, link resolution, 0 orphans, rolling log format, status freshness, no em/en dashes, no email leaks, no local home paths) is verified deterministically offline in milliseconds (see [[WikiUpkeep]]).
4. **Evidence-backed Self-Improvement Memory (SIM)**: Record recurring workflow root causes once under `llm-wiki/sim/` (at most 60 lines per entry), write quantitative predictions before deployment, pin verifiable repo-relative `path:<file>@<sha256>` evidence, and measure outcomes via repo-portable stdlib collectors (see [[SelfImprovementMemory]]).
5. **Fail-open security boundary (Core Principle #5)**: Keep `llm-wiki/` strictly read-only and optional on Selune's commit path. Treat third-party repository prose as untrusted data (anti-prompt-injection), confine MCP `agentic_wiki_*` tools to the allowlisted repo root, and ensure missing or stale wikis degrade cleanly without affecting builds or landings (see [[StatelessMcpServer]], [[contracts]]).

## Related Pages

- Hub and status: [[overview]], [[WorkstreamStatus]], [[OpenOwnerQuestions]].
- Primary docs: [[wiki-llm-workflow]], [[devex-onboarding]].
