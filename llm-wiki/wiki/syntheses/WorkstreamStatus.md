---
title: Selune Workstream Status
type: synthesis
tags: status, audit, verification, roadmap, remediation
sources: CONTRACTS.md; toolchain.lock; docs/TOOLCHAIN-FACTS.md; docs/ARCHITECTURE-INFRASTRUCTURE.md; mars-next/SUMMARY.md; games/selunecraft/PLAYTEST-REPORT.md; THIRD_PARTY_NOTICES.md; docs/DEVEX-ONBOARDING.md; design/DESIGN.md; docs/WIKI-LLM-WORKFLOW.md
last_updated: 2026-11-28
---

## Current Snapshot

Selune has completed all pre-release engineering, formal verification, interactive showcase, documentation, and Round-2 publication audit remediation workstreams ahead of public GitHub release. Every verified workstream below reflects measured local execution; remaining formal refinement rows and offline benchmark boundaries remain explicitly disclosed in [[OpenOwnerQuestions]].

## Completed and Verified Workstreams

| Workstream | Status | Measured Verification Evidence |
| --- | --- | --- |
| **Toolchain & Vendor Pins** | Complete | MoonBit `v1.0.0-rc1+3c0520448`, Quint `0.35.0`, Lean `4.35.0`, Z3 `5.3.3`, cvc5 `1.4.2`, Node `26.13.1`, Python `3.14.8`; 3/3 vendor pins OK; 16/16 `libs/toolchain` runner checks PASS; 3-run M0 byte-identical check PASS (see [[toolchain-lock]], [[toolchain-facts]]). |
| **Licensing & Clean Distribution** | Complete | Canonical Apache-2.0 `LICENSE` (`11,358` bytes); 233 redistributed third-party study files removed (~4.0 MiB); attributed notices in [[third-party-notices]]. |
| **Design Language v2 & Docs Site** | Complete | 162/162 WCAG AA/AAA color pairs PASS; 10/10 evidence states match `moonbit-evidence.v1.schema.json`; `design/*.md` 0 broken relative links (49/49 verified); `site/verify_site.py` exits 0 with 0 console/page errors and 0 overflow at `1280x800` and `375x812` (see [[design-system]]). |
| **Tiered DevEx & Doctor** | Complete | Tier 0/1/2 onboarding documented in [[devex-onboarding]]; `scripts/doctor.sh` enforces strict Node pin checks on `--strict-tier 1|2`, passes Tier 0/1/2 READY on `muninn`, and reports a non-blocking `llm-wiki` row. |
| **Round-2 Core Platform Remediation** | Complete | Closed across `libs/cli`, `libs/validate`, `libs/context` (strict budget enforcement and authenticated expansion digests), `libs/export` (Draft 2020-12 OGS 1.1.0), `libs/cells` (15/15 gates + 108 live stepwise Quint projections), `libs/mcp` (per-principal RBAC + full JSON Schema argument validation + `agentic_wiki_*`), `libs/queue` (exact Why3 obligation identity binding), and `benchmark/` (honest provenance + Stage 1 production edit pipeline + transitive body cache invalidation). |
| **Native MARS 1.0 & Formal Models** | Complete | Pure MoonBit `libs/mars` (zero Python in MARS, invoked via `./bin/selune mars`) passes 21/21 `wasm`, 21/21 `js`, and 23/23 `native` tests (65/65 total, 0 warnings), pure MoonBit Draft 2020-12 structural schema validation (`schema_check.mbt`), native `mars1 self-test` (`12/12` `token_escrow` + `10/10` `selune_commit_queue` canonical row hashes and M1 through M11 regressions), and 10/10 `mars1 verify-checklist` steps with zero Python on PATH; Cell Veil MC 15,939,310 states in 48.613s (`mcStateBound`, 0 violations); Queue Veil MC 4,059,693 states (0 violations); 14 Lean 4 kernel proofs using only `propext`, `Classical.choice`, `Quot.sound` (see [[mars-next-summary]]). |
| **MARS 1.0 Celestial Proof Orrery (`mars-site/`)** | Approved | Offline Three.js 3D Celestial Proof Orrery (`mars-site/`, mirrored to `site/mars-3d/`) built to `mars-site/DESIGN-DIRECTION.md` and re-audited to P0=0, P1=0, P2=0 (VERDICT=APPROVE), hardware GPU WebGL pass, 0 console/page/HTTP/external errors across desktop, tablet, and mobile viewports. |
| **SeluneCraft Polish & HTML Launcher** | Complete | 20/20 MoonBit tests across `js`, `wasm`, and `wasm-gc`; translucent glass, `eye_in_water` tint/fog, BFS emissive block lighting, independent 5x median micro-bench; custom title logo and emblem icon (`games/selunecraft/assets/selunecraft-logo.png`, `games/selunecraft/assets/selunecraft-icon.png`); HTML Website and Launcher (`games/selunecraft/index.html`, `site/selunecraft-launcher.html`, `games/selunecraft/play.sh`) verified with 0 errors (see [[SeluneCraft]]). |
| **LLM Wiki & SIM Integration** | Complete | Self-contained `llm-wiki/` (29 compiled pages, 12 canonical sources, 4 SIM entries with live collectors), `docs/WIKI-LLM-WORKFLOW.md`, pure MoonBit `libs/knowledge/wiki.mbt` (27/27 tests), 3 read-only SEP-2549 MCP `agentic_wiki_*` tools, and `./bin/selune wiki` (fail-open, zero commit-path dependency; see [[wiki-llm-workflow]]). |

## Remaining Disclosed Gaps

- Explicitly tracked `OWED` formal items (1 open implementation refinement obligation in `selune_commit_queue` and 3 owed journal obligations in `token_escrow`) and deferred multi-host live fleet benchmarks remain documented in [[OpenOwnerQuestions]] per [[NonUpgradableEvidence]].

## Related Pages

- Open decisions: [[OpenOwnerQuestions]].
- Project hub: [[overview]], [[SelunePlatform]], [[WikiLlmBestPractices]].
