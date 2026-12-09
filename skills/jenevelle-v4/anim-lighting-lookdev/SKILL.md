---
name: anim-lighting-lookdev
description: Produce a luminance value map and shading-independent binary silhouette comparison for the pinned shot.
---

# Lighting Value Map and Silhouette Review (`anim-lighting-lookdev`)

Measures subject-to-background luminance value separation and computes shading-independent binary silhouette IoU against the reference render.

## Trigger and Routing Metadata

- **Primary trigger:** `lighting-lookdev-review`
- **Supporting triggers:** `value-map-check`, `silhouette-parity`
- **Domain:** `lookdev`
- **Pipeline stage:** `review`
- **Route rank:** `60`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Subject and background relative luminance samples (`subject_luminance`, `background_luminance` in `[0, 1]`).
- Binary silhouette grids (`candidate_silhouette`, `reference_silhouette`) at pinned key frames.

## Outputs

- Value-map contrast and silhouette IoU report (`lighting-silhouette-report`).
- Low-contrast or silhouette-mismatch frame indices on violation.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-LOOK-01` | `key_to_bg_luminance_contrast` | `>= 3` | `ratio` | Minimum subject-to-background relative luminance contrast stays at or above 3.0:1. |
| `CRIT-LOOK-02` | `silhouette_iou` | `>= 0.95` | `ratio` | Shading-independent binary silhouette IoU against the reference render stays at or above 0.95. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
