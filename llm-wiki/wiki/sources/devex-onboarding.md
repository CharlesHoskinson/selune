---
title: Tiered Developer Onboarding Guide
type: source
date: 2026-11-28
source_file: docs/DEVEX-ONBOARDING.md
source_url: local
tags: devex, onboarding, doctor, cli, tiers
sources: docs/DEVEX-ONBOARDING.md
last_updated: 2026-11-29
---

## Summary

`docs/DEVEX-ONBOARDING.md` defines Selune's three-tier developer onboarding path (Tier 0 2-Minute Core, Tier 1 Local Agent Workflow, Tier 2 Full Formal Verification) paired with the pure-Bash `scripts/doctor.sh` environment checker and the unified `./bin/selune` CLI wrapper.

## Key Claims

- **Tier 0 (2-Minute Core, portable wasm-gc/js)**: Requires only MoonBit 1.0 RC1 (`moon` and `moonc`) to build and test portable wasm-gc/js libraries and starter modules (zero Python required; site verification runs via pure-MoonBit `./bin/selune verify-site`).
- **Tier 1 (Local Agent Workflow)**: Adds Git 2.56+, Node.js (`26.13.1`), `bubblewrap 0.13.1`, a C compiler, and `libsqlite3` (`sqlite3.h` + `-lsqlite3`) for native tests, C stubs, `agentic` CLI, native `libs/mcp`, worktree cells, and `mars check` / `hello` without Tier 2 solvers.
- **Tier 2 (Full Formal Verification)**: Adds Quint `0.35.0`, Lean `4.35.0`, Veil `2.0`, Z3 `5.3.3`, and cvc5 `1.4.2` to run `moon prove`, Quint/Veil bounded model checks, Lean kernel audits, and `mars audit`.
- **Automated environment diagnostics (measured)**: `scripts/doctor.sh` supports `--json` and `--strict-tier 0|1|2`, reading expected versions directly from `toolchain.lock` and verifying all three tiers READY on `muninn` (and exiting 1 on degraded environments).
- **Non-blocking wiki health**: Includes an optional `llm-wiki` status row reporting compiled page count and lint status without failing Tier 0/1/2 builds.

## Key Quotes

- Contributors can inspect docs, query the compiled wiki, and play SeluneCraft at Tier 0 before installing MoonBit or formal solvers.

## Connections

- Reads pins from [[toolchain-lock]] and surfaces checks in [[SelunePlatform]] and [[WikiUpkeep]].
- Connects developer commands to [[wiki-llm-workflow]] (`./bin/selune wiki`) and [[SeluneCraft]].

## Contradictions

- None recorded; supersedes earlier ad-hoc README setup notes that assumed every contributor had Quint and Lean preinstalled.
