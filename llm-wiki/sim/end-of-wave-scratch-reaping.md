---
id: end-of-wave-scratch-reaping
root_cause: Parallel agent waves leave completed cell directories, audit scratch archives, and /tmp build artifacts unreaped across waves, keeping /tmp above the 1 GiB RAM/GPU-memory host cap and accumulating multi-GiB scratch bloat
opened: 2026-12-01
aliases: 
---
# end-of-wave-scratch-reaping

Evidence: docs/warden/WARDEN-LOG.md:35-38,50,821,898,1267,1365-1367 (SIM-3; /tmp stayed over the 1 GiB host limit at 1121 MiB across all 81 ticks from Tick 0 through Tick 81, while /mnt/ai-scratch peaked at 16 GiB / 50 percent during Round-2 fan-out with 3.65 GiB lingering from cancelled audit scratch)

## A1 | date=2026-12-01 | audit=warden-ticks-0-81-process-audit | lane=host-hygiene | model=selune-maintainer | state=proposed | recorded=2026-12-01T16:01 | written_at=2026-12-01T16:01 | commit=220af05
- edit: Enforce an end-of-wave scratch reaper checklist and ./bin/selune warden gate host check that deletes closed wave scratch directories and stale /tmp artifacts using explicit literal paths and verifies /tmp stays strictly below 1024 MiB and /mnt/ai-scratch below 80 percent
- why: Mandatory wave-end reaping recovers unified CPU/GPU RAM headroom before subsequent build or audit waves start and closes the 81-tick persistent WD-HOST-TMP violation
- predict: wave_scratch_cap_violations == 0
- observed: (pending)
- window: 24h
- owner: cleanup-wave-cell10
- due: 2026-12-04T16:00
