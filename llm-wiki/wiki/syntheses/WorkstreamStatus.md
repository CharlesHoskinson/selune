---
title: Selune Workstream Status
type: synthesis
tags: status, audit, verification, roadmap, remediation
sources: CONTRACTS.md; toolchain.lock; docs/TOOLCHAIN-FACTS.md; docs/ARCHITECTURE-INFRASTRUCTURE.md; mars-next/SUMMARY.md; games/selunecraft/PLAYTEST-REPORT.md; THIRD_PARTY_NOTICES.md; docs/DEVEX-ONBOARDING.md; design/DESIGN.md; docs/WIKI-LLM-WORKFLOW.md; openspec/changes/selune-v030/proposal.md; openspec/changes/selune-v030/PLAN-15-CELLS.md
last_updated: 2026-11-30
---

## Current Snapshot

Selune has completed all pre-release engineering, formal verification, interactive showcase, documentation, and Round-2 publication audit remediation workstreams ahead of public GitHub release. Every verified workstream below reflects measured local execution; remaining formal refinement rows and offline benchmark boundaries remain explicitly disclosed in [[OpenOwnerQuestions]].

## Completed and Verified Workstreams

| Workstream | Status | Measured Verification Evidence |
| --- | --- | --- |
| **Toolchain & Vendor Pins** | Complete | MoonBit `v1.0.0-rc1+3c0520448`, Quint `0.35.0`, Lean `4.35.0`, Z3 `5.3.3`, cvc5 `1.4.2`, Node `26.13.1`; 3/3 vendor pins OK; zero Python anywhere in repo (`0` `.py` files, `0` Python shebangs); pure-MoonBit `libs/toolchain/cmd` checks PASS; 3-run M0 byte-identical check PASS (see [[toolchain-lock]], [[toolchain-facts]]). |
| **Licensing & Clean Distribution** | Complete | Canonical Apache-2.0 `LICENSE` (`11,358` bytes); 233 redistributed third-party study files removed (~4.0 MiB); attributed notices in [[third-party-notices]]. |
| **Design Language v2 & Docs Site** | Complete | 162/162 WCAG AA/AAA color pairs PASS; 10/10 evidence states match `moonbit-evidence.v1.schema.json`; `design/*.md` 0 broken relative links (49/49 verified); pure-MoonBit `./bin/selune verify-site` exits 0 (`10` pages, `23` assets, `0` console/page/HTTP errors, `0` overflow at `1280x800` and `375x812`; see [[design-system]]). |
| **Tiered DevEx, Fork & 5 Agent CLI Adapters** | Complete | Tier 0/1/2 onboarding in [[devex-onboarding]]; `scripts/doctor.sh` passes Tier 0/1/2 READY with zero Python; universal fork discovery (`AGENTS.md`, `llms.txt`, `.mcp.json`, `.lsp.json`, `.claude-plugin/`, `.agents/skills/selune/`), pure-MoonBit `libs/adapter` (`13/13 x 3`), 5 language + 4 library manifests, `./bin/selune init`, and 5 native Agent CLI adapters (`grok`, `codex`, `claude-code`, `muse`, `agy`) with zero-Python `scripts/selune-guard-held-out.sh` (`18/18` cleared-env tests). |
| **Zero-Python Self-Hosted Core Platform** | Complete | All 59 Python scripts replaced in pure MoonBit 1.0 RC1 inside 11 isolated Selune Worktree Cells (`11/11` clean zero-checkout `git merge-tree` landings, `0` per-cell branches, `12/12` GC-reclaimed with `0` orphans): `libs/cli/cmd` wired to `CommitQueue`, `libs/cells/cmd` (`16/16` gates + `312` live Quint states + all 5 Opus `01b` GC race fixes + SQLite auto-migration), `libs/validate/cmd` (`14/14` escape tests), `libs/export` (OGS 1.1.0 + binary `.scip` Proto3), `libs/policy` (`13/13` mutants killed), `libs/context`, `libs/mcp` (`10/10` groups / `117/117` assertions), `benchmark/mbt`, and `docs/TRUSTED-BASE.md` + pinned `Containerfile`. |
| **Native MARS 1.0 & Live Formal Proofs** | Complete | Pure MoonBit `libs/mars` (`./bin/selune mars`) passes 21/21 `wasm`, 21/21 `js`, and 23/23 `native` tests, `mars1 self-test`, and `10/10` `verify-checklist` with zero Python on PATH; `./bin/selune prove all` discharges `76` live Z3 5.3.3 goals across `12/12` packages (`0` timeouts, `0` failures, `0` axiomatized); `(cd spec && lake build)` succeeds (`1293` jobs, `0` errors, `0` sorry); Quint `cell_lifecycle_gc_hardened` 500 samples `0` violations (see [[mars-next-summary]]). |
| **MARS 1.0 Celestial Proof Orrery (`mars-site/`)** | Verified locally | The explorer traces 28 source statements and shows release blockers from pinned audit outputs. The 3D view and HTML inspector use the same selection. Both copies passed the MoonBit browser verifier, including a corrupted audit response, a bound source edit and an edit with zero affected rows. |
| **SeluneCraft v2 & HTML Launcher** | Complete | Full Survival/Creative voxel sandbox in `games/selunecraft/` (mirrored to `site/play/` and `site/selunecraft-launcher.html`): `8/8` Z3 `moon prove` survival kernel, 27-row MARS 1.0 ledger, `68/68` native and JS tests incl. 8 immutable `held_out_tests/` suites (`41/41`), 32 blocks, 3 biomes, caves, ores, 4 mobs, 8 lunar phases, 9-pass WebGL2 renderer, 23 mastered ElevenLabs MP3 audio cues in 3-bus HRTF mixer, 4 GPT-6.2-Sol illustrations, and pure-MoonBit JS verifier (`0` errors; see [[SeluneCraft]]). |
| **LLM Wiki & SIM Integration** | Complete | Self-contained `llm-wiki/` (compiled pages, canonical sources, 4 SIM entries with pure-MoonBit `llm-wiki/tools/mbt/` lint/SIM/collector + `8/8` Z3 `moon prove` invariants), `docs/WIKI-LLM-WORKFLOW.md`, pure MoonBit `libs/knowledge/wiki.mbt` (27/27 tests), 3 read-only SEP-2549 MCP `agentic_wiki_*` tools, and `./bin/selune wiki` (fail-open, zero commit-path dependency; see [[wiki-llm-workflow]]). |
| **Selune v0.2.1 Shipped** | Complete | Released `v0.2.1` on `master` (`ec0b02d`) and GitHub Pages (GREEN): SeluneCraft v2 navigation/audio/persistence hardening (`519/519` JS + Wasm tests, `61` live Z3 proofs under default + machine-int, `21/21` kernel bypass, `114` MARS rows `0` diagnostics, Dreamscape KG Gen 9, measured). |
| **Selune v0.3.0 (Crypto, Protocol Vocab & Dreamscape X.509)** | Confirm-of-Fix (Sol + Fable 5.2) | All 15 disjoint cells, Tasks `6.1`/`6.2`, and all 34/34 Round-1 review blockers (`SOL-V030-01` to `04` + `RB-01` to `RB-30`) remediated and committed clean on `master` (`c4d5bf5`, tree `e44e433c`, zero Python): `libs/ramdisk` `405/405` (incl. native `ca`/`tenant`/`enroll`/`seat`/`renew`/`transfer`/`migrate`/`daemon` CLI), all 11 portable modules `4/4` targets (`native`/`wasm`/`wasm-gc`/`js`), `libs/crypto_ffi` `11/11` + `3,218/3,218` C `-O2` and ASan/UBSan, `libs/sim` `103/103`, `libs/mars` `41/41` native + `10/10` x 4 `src`, 12/12 live multi-process `./bin/selune dreamscape` checks, 4 real cryptographic per-goal JSON `ProofReceipt` + `ProofGatePolicy` artifacts verified via `./bin/selune mars verify-proof-receipt` (33/33 Dreamscape + 15/15 crypto VCs under default and machine-int preludes plus negative control), MARS `79/79` coverage (`150` rows, `3/3` Quint models, `9/9` mutants), and Dreamscape KG `ws-selune-v030` Gen 4 hydrated on RAM; entering parallel Confirm-of-Fix review with Codex Sol (`GPT-6.2-Sol high`) + Claude Fable 5.2 (`claude-fable-5-2` high) (see [[selune-v030-spec]]). |

## Remaining Disclosed Gaps

- Explicitly tracked `OWED` formal items (1 open implementation refinement obligation in `selune_commit_queue` and 3 owed journal obligations in `token_escrow`) and deferred multi-host live fleet benchmarks remain documented in [[OpenOwnerQuestions]] per [[NonUpgradableEvidence]].

## Related Pages

- Open decisions: [[OpenOwnerQuestions]].
- Project hub: [[overview]], [[SelunePlatform]], [[WikiLlmBestPractices]].
