---
name: anim-camera-cinematography
description: Render framing and motion overlays and verify projected subject bounds, headroom ratio, and consistent screen direction.
---

# Camera Framing and Cinematography (`anim-camera-cinematography`)

Checks subject containment within camera NDC safe bounds, minimum headroom ratio, and 180-degree screen-direction continuity across the shot.

## Trigger and Routing Metadata

- **Primary trigger:** `camera-cinematography`
- **Supporting triggers:** `camera-framing-continuity`, `camera-constraint`
- **Domain:** `cinematography`
- **Pipeline stage:** `review`
- **Route rank:** `25`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Pinned camera bookmark (`subject_bounds_ndc`, `headroom_ratio_min`, `screen_direction`).
- Per-frame projected subject NDC bounding boxes (`min_x`, `max_x`, `min_y`, `max_y`) and screen-space centroid X.

## Outputs

- Framing and screen-direction overlay report (`camera-framing-report`).
- Exact out-of-frame or screen-direction flip frame indices on violation.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-CAM-01` | `subject_ndc_bounds_contained` | `== true` | `bool` | Projected subject bounding box remains strictly inside declared camera NDC safe bounds. |
| `CRIT-CAM-02` | `headroom_ratio_min` | `>= 0.08` | `ratio` | Minimum normalized top headroom (1 - max_y) / 2 stays at or above 0.08. |
| `CRIT-CAM-03` | `screen_direction_consistent` | `== true` | `bool` | Subject horizontal screen travel preserves the declared screen direction without crossing the axis. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
