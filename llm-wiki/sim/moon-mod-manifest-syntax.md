---
id: moon-mod-manifest-syntax
root_cause: MoonBit 1.0 RC1 rejects legacy moon.mod.json, moon.pkg.json, and inline deps = [...] syntax
opened: 2026-11-28
aliases: 
---
# moon-mod-manifest-syntax

Early module scaffolds copied pre-RC1 JSON manifests and inline path dependencies, causing immediate moon check failures across workers. MoonBit 1.0 RC1 mandates moon.mod (`import { ... }`), moon.pkg DSL files, and per-module moon.work for local path deps.

## A1 | date=2026-11-28 | audit=wave1-m0 | lane=env-toolchain | model=gemini-4-neon-xhigh | state=deployed | recorded=2026-11-28T11:30 | deployed_at=2026-11-28T11:30
- edit: Documented verified MoonBit 1.0 RC1 moon.mod import block, moon.pkg DSL, and moon.work path rules in docs/TOOLCHAIN-FACTS.md and migrated all libs/ modules away from JSON manifests
- why: Broadcasting exact measured RC1 manifest syntax prevents every worker from emitting rejected moon.mod.json or deps = [...] files
- predict: moon_manifest_syntax_errors == 0
- observed: 2026-11-28T16:10 | met | moon_manifest_syntax_errors=0 | All 21 libs/ roots use moon.mod/moon.pkg DSL with 0 legacy JSON manifests | src audit/round1/SUMMARY.md
- recheck: 2026-11-28T17:15 | met | moon_manifest_syntax_errors=0 | window 2026-11-28T16:10..2026-11-28T17:15 | streak=2 | src llm-wiki/tools/sim_collectors/selune_metrics.py
- recheck: 2026-11-29T06:50 | met | moon_manifest_syntax_errors=0 | window 2026-11-28T16:10..2026-11-29T06:50 (same-window <24h) | streak=1 | written_at=2026-11-29T06:50 | src llm-wiki/sim/observations/2026-11-29-collect.txt
- recheck: 2026-11-30T19:58 | met | moon_manifest_syntax_errors=0 | window 2026-11-28T16:10..2026-11-29T16:10 | streak=2 | written_at=2026-11-30T19:58 | src llm-wiki/sim/observations/2026-11-30-collect.txt
- recheck: 2026-12-02T23:44:31.050698764Z | met | moon_manifest_syntax_errors=0 | window 2026-11-30T19:58:00Z..2026-12-01T19:58:00Z | streak=3 | written_at=2026-12-02T23:44:31.050698764Z | src llm-wiki/sim/observations/2026-12-02-collect.txt
- recheck: 2026-12-06T01:09:04.720091419Z | met | moon_manifest_syntax_errors=0 | window 2026-12-02T23:44:31.050698764Z..2026-12-03T23:44:31.050698764Z | streak=4 | written_at=2026-12-06T01:09:04.720091419Z | src llm-wiki/sim/observations/2026-12-06-collect.txt
- window: 24h
- evidence: path:docs/TOOLCHAIN-FACTS.md@dc7b3683347264791671b2712d8993beef728c7abb5c0125515550e5c67c3f46
- correction: 2026-11-28T16:10 2026-11-28T17:15 | historical 17:15 recheck streak=2 was same-window (<24h, true valid_streak=1) and cited deleted selune_metrics.py; 16:10 SUMMARY.md citation lacked metric key; preserved append-only and superseded by live full-repo MoonBit manifest collector log
- evidence: commit:975e0a4312be1575bf6b8ba5d9a525ff9a13ddeb:docs/TOOLCHAIN-FACTS.md
