---
id: pre-commit-hygiene-gate-drift
root_cause: Read-only watcher alerts without a blocking pre-commit hygiene gate allow non-ignored Python files, model/brand attribution tokens, stale MARS code_pin digests, and stale pkg.generated.mbti interfaces to persist across commits
opened: 2026-12-01
aliases: 
---
# pre-commit-hygiene-gate-drift

Evidence: docs/warden/WARDEN-LOG.md:19-48,1330-1373 (SIM-1; Tick 81 automated sweep flagged 5 non-ignored .py files, 55 files with WD-ATTR-002 hits, and 2 stale libs/mcp/cmd .mbti interfaces despite active watcher; extends warden-session-start-hygiene-drift)

## A1 | date=2026-12-01 | audit=warden-ticks-0-81-process-audit | lane=warden-cleanup | model=selune-maintainer | state=proposed | recorded=2026-12-01T16:01 | written_at=2026-12-01T16:01 | commit=220af05
- edit: Wire a fast non-Python pre-commit hygiene gate via ./bin/selune warden gate with word-boundary and historical-name exclusions that blocks commits containing non-ignored Python scripts, WD-ATTR-002 attribution leaks, stale MARS code_pin hashes, or stale pkg.generated.mbti interfaces
- why: Converting passive watcher alerts into a blocking pre-commit gate with calibrated exclusions stops hygiene regressions before commit instead of carrying them into release cleanup waves
- predict: pre_commit_hygiene_violations == 0
- observed: (pending)
- window: 24h
- owner: cleanup-wave-cell01-06
- due: 2026-12-04T16:00
