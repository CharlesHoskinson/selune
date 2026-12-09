---
name: anim-spacing-curves
description: Plot spacing and finite-difference derivatives (velocity, acceleration, jerk) and verify key reduction against an approved pose error tolerance.
---

# Spacing and Curve Derivative Analysis (`anim-spacing-curves`)

Computes velocity, acceleration, and jerk on the rational sample clock and validates reduced keyframe curves against a millimeter pose error bound.

## Trigger and Routing Metadata

- **Primary trigger:** `spacing-curve-analysis`
- **Supporting triggers:** `spacing-curve-fidelity`, `key-reduction-check`
- **Domain:** `curves-and-spacing`
- **Pipeline stage:** `spline`
- **Route rank:** `30`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Sampled dense 3D trajectory positions (`dense_positions_m`) at rational `sample_rate`.
- Key-reduced trajectory positions (`reduced_positions_m`) on identical frame indices.
- Approved thresholds: `max_jerk_mps3` (`m/s^3`) and `pose_reduction_error_mm` (`mm`).

## Outputs

- Spacing derivative and key-reduction report (`spacing-curve-metric-report`).
- Per-frame pose error trace and exact triggering frame indices on violation.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-SPACE-01` | `max_jerk_mps3` | `<= 180` | `m/s^3` | Peak third-order finite-difference jerk stays at or below 180.0 m/s^3. |
| `CRIT-SPACE-02` | `pose_reduction_error_mm` | `<= 4` | `mm` | Maximum pose deviation introduced by key reduction stays at or below 4.0 mm. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
