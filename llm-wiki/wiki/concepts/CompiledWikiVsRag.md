---
title: Compiled Wiki vs Query-Time RAG
type: concept
tags: llm-wiki, rag, knowledge-management, karpathy, architecture
sources: docs/WIKI-LLM-WORKFLOW.md; CONTRACTS.md
last_updated: 2026-11-28
---

## Definition

Compiled Wiki vs Query-Time RAG contrasts two strategies for giving LLM agents persistent project knowledge. Traditional RAG chunks raw documents and retrieves fragments via vector similarity at query time, forcing the model to re-synthesize cross-file relationships, resolve contradictions, and rediscover architecture on every prompt. Karpathy's **LLM Wiki** pattern (`gist 442a6bf555914893e9891c11519de94f`) compiles raw sources once into a small, structured, interlinked Markdown wiki that agents navigate index-first.

## Comparison in Selune

| Dimension | Query-Time RAG | Selune `llm-wiki/` |
| --- | --- | --- |
| **Synthesis cost** | Re-derived on every query from isolated chunks | Compiled once on `ingest` and updated incrementally |
| **Navigation** | Embedding index + vector database | `wiki/index.md` catalog + double-bracket wikilinks (zero vector DB) |
| **Contradiction handling** | Often returns conflicting stale and new chunks together | Explicit `Contradictions` section and `log.md` timeline |
| **Structural integrity** | Silent chunk drift and orphaned notes | Deterministic LLM-free `lint.py` (0 broken links, 0 orphans) |
| **Authority boundary** | Blurs retrieved prose with code truth | Explicit `source_file` pointers; primary code/spec always wins |

## Integration Boundary

- Selune pairs `llm-wiki/` with compiler-authoritative `libs/facts` (for exact AST/call-graph truth) and `libs/context` (for budgeted token packing).
- Under Core Principle #5 (`CONTRACTS.md`), `llm-wiki/` is strictly optional and fail-open on the commit path; `libs/knowledge/wiki.mbt` and [[StatelessMcpServer]] return clean degraded bundles if the wiki is absent.

## Related Pages

- Companion practices: [[WikiUpkeep]], [[SelfImprovementMemory]], [[WikiLlmBestPractices]].
- Primary sources: [[wiki-llm-workflow]], [[contracts]].
- Consumers: [[StatelessMcpServer]], [[SelunePlatform]].
