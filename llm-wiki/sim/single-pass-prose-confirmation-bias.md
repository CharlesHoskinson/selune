---
id: single-pass-prose-confirmation-bias
root_cause: Single-agent mathematical prose drafting suffers self-confirmation bias, symbol clutter, handwaves, and AI cadence drift without an independent editor pass
opened: 2026-11-30
aliases: 
---
# single-pass-prose-confirmation-bias

Addressed by reusable skills/halmos/ (51,640-word corpus, pure-MoonBit lint_mbt/) and zero-Python skills/humanizer/

## A1 | date=2026-11-30 | audit=v030-halmos-skill | lane=skills-halmos | model=selune-maintainer | state=deployed | recorded=2026-11-30T23:18 | deployed_at=2026-11-30T23:18 | written_at=2026-12-01T06:44 | commit=d7f5d8f | backfilled=true
- edit: Installed skills/halmos/ enforcing mandatory fresh-context Twin-Agent drafting and editing (halmos-drafter + halmos-editor, 15-point Red-Pencil Rubric, <= 2 cycle cap, pure-MoonBit lint_mbt/) plus mandatory zero-Python skills/humanizer/ pass
- why: Separating content drafting from independent red-pencil editing and deterministic linting eliminates symbol-initial sentences, banned handwaves, caricature, and AI slop
- predict: halmos_twin_lint_failures == 0
- observed: 2026-11-30T23:35 | met | halmos_twin_lint_failures=0 | skills/halmos/ deployed with 51,640-word MANIFEST-pinned corpus, pure-MoonBit lint_mbt/ passing tests, Twin-Agent 15-point rubric, and zero-Python skills/humanizer/ pass | written_at=2026-12-01T06:44 | backfilled=true | uncommitted_prediction=true | src llm-wiki/sim/observations/2026-11-30-v030-milestones.txt
- recheck: 2026-12-02T23:46 | met | halmos_twin_lint_failures=0 | window 2026-11-30T23:35..2026-12-02T23:46 Wave 2 integrated master: skills/halmos/lint_mbt native tests 6/6 passed with 0 failures and Warden WD-DOC-001 0C/0H | streak=2 | written_at=2026-12-02T23:46 | src llm-wiki/sim/observations/2026-12-02-v032-w2-recheck.txt
- window: 24h
- evidence: path:skills/halmos/SKILL.md@5e86c63e9569dff35d3f67d206a796cf1e508bcfdc26ccafaac5430977352f60
