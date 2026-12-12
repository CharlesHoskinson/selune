---
title: Selune Warden Persistent Process Watcher Skill
type: source
date: 2026-12-01
source_file: skills/warden/SKILL.md
source_url: local
tags: warden, governance, hygiene, watchdog, cag, sim
sources: skills/warden/SKILL.md; docs/warden/WARDEN-LOG.md
last_updated: 2026-12-01
---

## Summary

`skills/warden/SKILL.md` specifies the mandatory Session-Start Protocol (mirrored in `AGENTS.md` and `CLAUDE.md`) for Selune's built-in pure-MoonBit persistent process watcher (`libs/warden/`, CLI `./bin/selune warden <init|tick|gate|status|brief>`), which executes 5-minute read-only audit ticks, appends findings to `docs/warden/WARDEN-LOG.md`, enforces pre-freeze gates, and promotes recurring workflow improvements into `llm-wiki/SIM.md`.

## Key Claims

- **Read-only session-start watcher (measured)**: Launches via `./bin/selune warden init` and runs 5-minute recurring `./bin/selune warden tick --json` checks without mutating product source code; `docs/warden/WARDEN-LOG.md` is its sole append-only audit log.
- **Six automated check families (measured)**: Guards `.gitignore`-aware zero-Python hygiene, word-boundary attribution leak scanning (`WD-ATTR-001`, `WD-ATTR-002`), MARS `code_pin` digests and `stubbed` rows with a `WHERE` premise that has no `drop` (`WD-MARS-003`), formal proof-mirror and `.mbti` staleness (`WD-DRIFT-001`, `WD-MBTI-001`), host disk/RAM safety (`STOP` flag, `/mnt/ai-scratch`, `/tmp`, `/dev/shm`, worktrees), and active stream liveness.
- **Permanent 36-gate cryptographic checklist guard (measured)**: `libs/warden/checks.mbt` permanently enforces `WD-CAG-001`, `WD-CAG-002`, and `WD-CAG-003` verifying existence, JSON validity, and full `36/36` `CAG-01` to `CAG-36` coverage in `docs/crypto-assurance/crypto-hard-gate-checklist.json`.
- **SIM promotion pipeline (`SIM-1` to `SIM-4`)**: Captures recurring cross-cell failure modes (pre-commit hygiene gate, optimization-to-proof-mirror coupling, end-of-wave scratch reaping, and single-source Silverfire ABI parity) directly into `llm-wiki/SIM.md`.

## Key Quotes

- Warden never modifies product source code; its sole writable artifact is the append-only audit log at `docs/warden/WARDEN-LOG.md`.

## Connections

- Primary source for [[SeluneWarden]], [[SkillsAndAuditGovernance]], [[CryptoAssuranceChecklist]], and [[SelfImprovementMemory]] (`warden-session-start-hygiene-drift`).
- Enforces permanent hygiene alongside [[bounded-audit-protocol]] and [[WorkstreamStatus]].

## Contradictions

- None recorded; pre-existing historical `.py` files under `games/selunecraft/` and attribution tokens outside newly written modules are flagged transparently on live ticks until scheduled cleanup.
