---
name: anim-locomotion
description: Check foot contact slide velocity, ground penetration, root lateral drift, and loop continuity on a pinned gait cycle.
---

# Locomotion Gait and Contact Verification (`anim-locomotion`)

Quantifies foot-plant sliding, ground-plane penetration, root trajectory drift, and loop wrap discontinuity across rational clip frames.

## Trigger and Routing Metadata

- **Primary trigger:** `locomotion-gait-cycle`
- **Supporting triggers:** `walk-cycle`, `gait-check`
- **Domain:** `locomotion`
- **Pipeline stage:** `polish`
- **Route rank:** `15`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Pinned gait sample clock (`sample_rate = { num, den }`) and ground plane height (`ground_y_m`).
- Per-frame foot contact samples (`frame`, `foot_pos_m`, `in_contact`) and root trajectory samples (`root_pos_m`).
- Loop closure reference (`loop_end_extrapolated_m`, `loop_start_m`).

## Outputs

- Gait contact and loop continuity metric report (`locomotion-gait-report`).
- Exact triggering frame indices for foot slide, penetration, drift, or seam discontinuity.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-LOCO-01` | `foot_contact_slide_mps` | `<= 0.04` | `m/s` | Horizontal foot velocity during planted contact frames stays at or below 0.04 m/s. |
| `CRIT-LOCO-02` | `ground_penetration_m` | `<= 0.005` | `m` | Maximum depth below the ground plane stays at or below 0.005 m. |
| `CRIT-LOCO-03` | `root_lateral_drift_m` | `<= 0.02` | `m` | Maximum root lateral deviation from forward axis stays at or below 0.02 m. |
| `CRIT-LOCO-04` | `loop_position_discontinuity_m` | `<= 0.008` | `m` | Pose wrap discontinuity between cycle end and frame 0 stays at or below 0.008 m. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
