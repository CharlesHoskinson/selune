---
title: Selune Knowledge Base Overview
type: overview
tags: selune, overview, index, architecture, verification, llm-wiki
sources: CONTRACTS.md; toolchain.lock; docs/TOOLCHAIN-FACTS.md; docs/ARCHITECTURE-INFRASTRUCTURE.md; docs/MARS.md; docs/DEVEX-ONBOARDING.md; design/DESIGN.md; mars-next/SUMMARY.md; mars-next/spec/MARS-1.0-SPEC.md; games/selunecraft/PLAYTEST-REPORT.md; THIRD_PARTY_NOTICES.md; docs/WIKI-LLM-WORKFLOW.md; openspec/changes/selune-v030/proposal.md; openspec/changes/selune-v030/PLAN-15-CELLS.md
last_updated: 2026-11-30
---

## What Selune Is

[[SelunePlatform]] is a MoonBit 1.0 RC1 agentic software engineering platform combining compiler-resolved semantic code intelligence, isolated [[WorktreeCells]], a [[SpeculativeCommitQueue]] with [[ReadSetSemanticReplay]], the [[MarsObligationCompiler]], a [[StatelessMcpServer]], the [[LedgerFlow]] reference application, and the [[SeluneCraft]] WebAssembly + WebGL2 voxel showcase.

This `llm-wiki/` directory is Selune's compiled, deterministic, optional knowledge base (Core Principle #5). Start at `wiki/index.md` for a full page catalog or `SIM.md` before changing workflow rules, manifests, proof bounds, design tokens, or metric surfaces. Primary files in the repository always take precedence over wiki summaries.

## Architecture and Entities

- [[SelunePlatform]]: 21 MoonBit 1.0 RC1 libraries, pinned `ToolchainDigest`, Apache-2.0 release posture, tiered onboarding, and closed Round-2 remediation across core libraries, benchmarks, and `design/*.md` (0 broken relative links, measured).
- [[MarsObligationCompiler]]: Pure MoonBit 1.0 RC1 MARS 1.0 obligation compiler (`libs/mars`, zero Python code in MARS, invoked via `./bin/selune mars`, passing 21/21 `wasm`, 21/21 `js`, and 23/23 `native` MoonBit tests, `mars1 self-test`, and 10/10 `mars1 verify-checklist` across `12/12` `token_escrow` and `10/10` `selune_commit_queue` canonical row hashes, measured), plus the approved offline Three.js Celestial Proof Orrery (`mars-site/`, mirrored to `site/mars-3d/`, P0=0/P1=0/P2=0, hardware GPU WebGL pass, measured).
- [[WorktreeCells]]: OS-isolated execution worktrees with private Git object stores, leased collectors, 15/15 live gates plus 108 stepwise Quint projections, 15,939,310 Veil MC states bounded, and 8 Lean 4 proofs (measured).
- [[SpeculativeCommitQueue]]: Compare-and-swap tree publication, batch validation, atomic revert journaling, exact Why3 obligation identity binding, 4,059,693 Veil MC states, and 5 Lean 4 proofs (measured).
- [[StatelessMcpServer]]: MCP `2026-07-28` horizontal stateless server with SEP-2549 sorted tool catalogs, per-principal RBAC, full JSON Schema argument validation, and read-only `agentic_wiki_*` tools.
- [[LedgerFlow]]: 7-package double-entry accounting beta application exercising checked arithmetic proofs, authenticated APIs, production-pipeline Stage 1 edits, transitive body cache invalidation, and held-out acceptance tests.
- [[SeluneCraft]]: Pure MoonBit WASM + WebGL2 voxel showcase (20/20 MoonBit tests across `js`/`wasm`/`wasm-gc`, translucent glass, `eye_in_water` tint/fog, BFS emissive lighting, independent 5x median micro-bench, 49 chunks in 1.0 to 1.5s, 60 FPS vsync cap, 0 errors, measured) paired with its custom logo/icon (`games/selunecraft/assets/selunecraft-logo.png`, `games/selunecraft/assets/selunecraft-icon.png`) and HTML Website and Launcher (`games/selunecraft/index.html`, `site/selunecraft-launcher.html`, `games/selunecraft/play.sh`).

## Core Concepts

- [[ContentAddressedIdentity]]: `DefId`, `BodyHash`, `ApiHash`, `ToolchainDigest`, and canonical MARS row digests.
- [[NonUpgradableEvidence]]: Strict 10-state evidence lattice across JSON schemas, MARS obligations, design tokens, and provenance-labeled metrics.
- [[ReadSetSemanticReplay]]: Compiler-resolved dependency read sets enabling sound speculative landing without full re-execution.
- [[ThreeLevelAssurance]]: Complementary separation of tests/DST, bounded Quint/Veil model checking, and unbounded Lean 4 kernel/refinement proofs.
- [[CompiledWikiVsRag]]: Why compiled interlinked Markdown and `wiki/index.md` beat query-time chunk RAG for engineering repositories.
- [[SelfImprovementMemory]]: Root-cause failure memory under `llm-wiki/sim/` with pre-deploy predictions, hashed evidence, and repo-local collectors.
- [[WikiUpkeep]]: Deterministic LLM-free linting (`lint.py`, `sim.py`), rolling logs, portability, and zero-orphan hygiene.

## Syntheses and Primary Sources

- Status and governance: [[WorkstreamStatus]], [[OpenOwnerQuestions]], [[WikiLlmBestPractices]].
- Ingested sources (13 source pages): [[contracts]], [[toolchain-lock]], [[toolchain-facts]], [[architecture-infrastructure]], [[mars-guide]], [[devex-onboarding]], [[design-system]], [[mars-next-summary]], [[mars-1-0-spec]], [[selunecraft-playtest-report]], [[third-party-notices]], [[wiki-llm-workflow]], and [[selune-v030-spec]].
