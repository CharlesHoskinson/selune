---
title: Selune Warden Persistent Process Watcher
type: entity
tags: warden, governance, hygiene, watchdog, cag, sim
sources: skills/warden/SKILL.md; docs/warden/WARDEN-LOG.md
last_updated: 2026-12-01
---

## Overview

Selune Warden (`libs/warden/`, invoked via `./bin/selune warden <init|tick|gate|status|brief>` and governed by `skills/warden/`) is Selune's built-in, pure-MoonBit persistent meta-process watcher. Mandated by the `AGENTS.md` and `CLAUDE.md` Session-Start Protocol, Warden runs alongside active engineering cells on a 5-minute read-only audit cadence, records structured findings to `docs/warden/WARDEN-LOG.md`, blocks unsafe freezes via `./bin/selune warden gate`, and promotes recurring workflow improvements into `llm-wiki/SIM.md`.

## Automated Check Families and Permanent Guards

- **Zero-Python and attribution hygiene (measured)**: Enforces `.gitignore`-aware zero-Python scanning (`WD-PY-001`) and word-boundary attribution leak detection (`WD-ATTR-001`, `WD-ATTR-002`) with historical and external-paper exclusions.
- **Formal ledger and interface freshness (measured)**: Detects stale MARS `code_pin` digests, `stubbed` MARS rows with a `WHERE` premise that has no `drop` (`WD-MARS-003`), formal proof-mirror mtime lag (`WD-DRIFT-001`), and stale `pkg.generated.mbti` files (`WD-MBTI-001`).
- **Permanent 36-gate cryptographic guard (`WD-CAG-001` to `WD-CAG-003`, measured)**: `libs/warden/checks.mbt` permanently verifies the presence, JSON validity, and exact `36/36` gate inventory (`CAG-01` to `CAG-36`) of `docs/crypto-assurance/crypto-hard-gate-checklist.json`.
- **Host safety and liveness (measured)**: Monitors disk-governor `STOP`, `/mnt/ai-scratch` utilization, `/tmp` (`<= 1 GiB` cap), `/dev/shm`, worktree counts, and active stream liveness.
- **SIM promotion pipeline (`SIM-1` to `SIM-4`)**: Captures recurring cross-cell defects (pre-commit hygiene gate, optimization-to-proof-mirror coupling, end-of-wave scratch reaping, and single-source Silverfire ABI parity) directly into [[SelfImprovementMemory]] (`warden-session-start-hygiene-drift`).

## Related Pages

- Primary source: [[selune-warden-skill]].
- Guarded subsystems: [[CryptoAssuranceChecklist]], [[FormalVerificationBridge]], [[SkillsAndAuditGovernance]], [[SelunePlatform]].
