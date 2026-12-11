---
name: anim-director
description: Build a shot list from staged beats and timing intent, validate timeline coverage, and record human approval of shot criteria.
---

# Animation Director (`anim-director`)

Structures a shot brief into contiguous staged beats on the rational clip clock and verifies explicit human approval of criteria before authoring.

## Trigger and Routing Metadata

- **Primary trigger:** `shot-planning-beats`
- **Supporting triggers:** `beat-coverage`, `director-signoff`, `locomotion-gait-cycle`
- **Domain:** `direction`
- **Pipeline stage:** `planning`
- **Route rank:** `10`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`, `SWB4-105`

## Inputs

- Pinned shot brief (`scene_revision`, `clip_id`, `sample_rate`, `frame_count`, `criteria_version`).
- Beat breakdown array with `[start_frame, end_frame]` bounds and non-empty `staged_intent`.
- Human approval record binding actor identity (`human:*`) to active `scene_revision` and `criteria_version`.

## Outputs

- Beat coverage and director approval metric report (`director-shot-list-report`).
- Gap/overlap frame indices and approval mismatch trace when validation fails.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-DIR-01` | `beat_timeline_coverage_ratio` | `== 1` | `ratio` | Contiguous beats cover every frame in [0, frame_count - 1] with zero gaps or overlaps. |
| `CRIT-DIR-02` | `human_criteria_approval_present` | `== true` | `bool` | Shot criteria carry explicit human approval matching the active scene revision and criteria version. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
