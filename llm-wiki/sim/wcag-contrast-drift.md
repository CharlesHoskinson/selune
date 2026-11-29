---
id: wcag-contrast-drift
root_cause: Muted dark-theme text and resting border tokens drift below WCAG AA contrast thresholds when edited without automated pair auditing
opened: 2026-11-28
aliases: 
---
# wcag-contrast-drift

Round-1 audit P2-04 flagged low muted-label contrast and drifted status badges in Design v1. Without a canonical three-tier token file audited across every surface pair, theme tweaks silently broke WCAG AA legibility.

## A1 | date=2026-11-28 | audit=round1-astra-audit | lane=env-toolchain | model=gemini-4-neon-xhigh | state=deployed | recorded=2026-11-28T16:15 | deployed_at=2026-11-28T16:15
- edit: Replaced Design v1 tokens with three-tier W3C DTCG docs/brand/tokens.json and DESIGN.md v2, raising Midnight and Vellum muted text and border contrast across all 162 pairs and aligning all 10 evidence states
- why: Centralizing verified hex pairs in docs/brand/tokens.json with automated WCAG AA/AAA checks stops dark-mode contrast regressions
- predict: wcag_contrast_failures == 0
- observed: 2026-11-28T16:25 | met | wcag_contrast_failures=0 | Verified 162/162 color pairs pass WCAG AA/AAA and search input borders reach 5.98:1 dark and 4.63:1 light | src docs/brand/tokens.json
- recheck: 2026-11-28T17:15 | met | wcag_contrast_failures=0 | window 2026-11-28T16:25..2026-11-28T17:15 | streak=2 | src llm-wiki/tools/sim_collectors/selune_metrics.py
- window: 24h
- evidence: path:docs/brand/tokens.json@e7cd330f2c3559e539575ef3cf1dd90bf9be9e3bd6434e4b4ea7854faa0dff11
