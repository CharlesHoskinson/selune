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
- recheck: 2026-11-29T06:50 | met | wcag_contrast_failures=0 | window 2026-11-28T16:25..2026-11-29T06:50 (same-window <24h) | streak=1 | written_at=2026-11-29T06:50 | src llm-wiki/sim/observations/2026-11-29-collect.txt
- recheck: 2026-11-30T19:58 | met | wcag_contrast_failures=0 | window 2026-11-28T16:25..2026-11-29T16:25 | streak=2 | written_at=2026-11-30T19:58 | src llm-wiki/sim/observations/2026-11-30-collect.txt
- recheck: 2026-12-02T23:44:31.050698764Z | met | wcag_contrast_failures=0 | window 2026-11-30T19:58:00Z..2026-12-01T19:58:00Z | streak=3 | written_at=2026-12-02T23:44:31.050698764Z | src llm-wiki/sim/observations/2026-12-02-collect.txt
- recheck: 2026-12-06T01:09:04.720091419Z | met | wcag_contrast_failures=0 | window 2026-12-02T23:44:31.050698764Z..2026-12-03T23:44:31.050698764Z | streak=4 | written_at=2026-12-06T01:09:04.720091419Z | src llm-wiki/sim/observations/2026-12-06-collect.txt
- window: 24h
- evidence: path:docs/brand/tokens.json@e7cd330f2c3559e539575ef3cf1dd90bf9be9e3bd6434e4b4ea7854faa0dff11
- correction: 2026-11-28T16:25 2026-11-28T17:15 | historical 17:15 recheck streak=2 was same-window (<24h, true valid_streak=1) and cited deleted selune_metrics.py; 16:25 tokens.json citation lacked metric key; preserved append-only and superseded by live WCAG contrast collector log
- audit_exception: round1-astra-audit | historical post-close filing (recorded=2026-11-28T16:15 was 10 minutes after round1-astra-audit closed at 2026-11-28T16:05); preserved verbatim without modifying AUDITS.tsv or committed history
