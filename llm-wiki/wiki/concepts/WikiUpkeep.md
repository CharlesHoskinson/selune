---
title: Wiki Upkeep and Deterministic Lint
type: concept
tags: lint, maintenance, log, hygiene, portability, security
sources: docs/WIKI-LLM-WORKFLOW.md; docs/DEVEX-ONBOARDING.md
last_updated: 2026-11-29
---

## Definition

Wiki Upkeep is the operational discipline that keeps `llm-wiki/` accurate, portable, orphan-free, and safe without requiring an LLM to check structural quality. Selune bundles self-contained stdlib tools (`llm-wiki/tools/lint.py` and `llm-wiki/tools/sim.py`) directly in the repository so any contributor or CI job can validate the wiki offline.

## Deterministic Lint Gates

- **Link and orphan hygiene**: Every double-bracket wikilink and relative `.md` link must resolve to an existing page, and every page in `sources/`, `entities/`, `concepts/`, and `syntheses/` must have at least one inbound link outside `index.md` (0 orphans).
- **Frontmatter and pointer verification**: Every page requires valid single-line YAML frontmatter (`title`, `type`, `tags`, `sources`, `last_updated`), body length at least 80 characters, and verified repo-relative paths in `raw/SOURCES.tsv` and `source_file`.
- **Rolling log discipline**: `wiki/log.md` enforces `## [YYYY-MM-DD HH:MM] <op> | <title>`, 1 to 4 bullet items per entry, strict chronological order, and backticked citations of every `sources/<slug>.md`; `overview.md` and `syntheses/WorkstreamStatus.md` must stay at or newer than the latest log date.
- **Portability and privacy**: Rejects em/en dashes, spaced hyphens, email addresses, and absolute local home or drive-mount paths.
- **SIM consistency**: `sim.py lint` verifies `SIM.md` matches `sim.py index`, every metric exists in `sim/metrics.json` with a working collector, every deployed evidence file hash matches disk, and no audit closed with unobserved attempts.

## Developer Entrypoints

- Direct scripts: `python3 llm-wiki/tools/sim.py index && python3 llm-wiki/tools/sim.py lint && python3 llm-wiki/tools/lint.py --write-index`.
- Selune CLI and task runners: `./bin/selune wiki lint`, `./bin/selune wiki sim`, `make wiki-lint`, and the non-blocking `llm-wiki` row in `scripts/doctor.sh` (see [[devex-onboarding]]).

## Related Pages

- Workflow context: [[CompiledWikiVsRag]], [[SelfImprovementMemory]], [[WikiLlmBestPractices]].
- Primary sources: [[wiki-llm-workflow]], [[devex-onboarding]].
