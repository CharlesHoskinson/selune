---
name: mocap-cleanup-retarget
description: Compare bone mapping completeness, third-derivative jerk reduction, and root drift before and after mocap filtering and retargeting.
---

# Mocap Cleanup and Retarget Verification (`mocap-cleanup-retarget`)

Measures pre-filter vs post-filter jerk reduction, verifies full bone-map coverage, and confirms root drift remains within tolerance on normalized interchange clips.

## Trigger and Routing Metadata

- **Primary trigger:** `mocap-cleanup-retarget`
- **Supporting triggers:** `motion-interchange`, `motion-capture-cleaning`
- **Domain:** `mocap-retarget`
- **Pipeline stage:** `cleanup`
- **Route rank:** `35`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`, `SWB4-104`

## Inputs

- Required target bones and source-to-target bone mapping (`required_target_bones`, `bone_map`).
- Pre-filter and post-filter 3D joint trajectories (`raw_positions_m`, `filtered_positions_m`) at rational `sample_rate`.
- Post-filter root drift measurement samples (`root_actual_m`, `root_expected_m`).

## Outputs

- Mocap cleanup before/after comparison report (`mocap-retarget-report`).
- Unmapped bones or residual jerk/drift triggering frames on failure.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-MOCAP-01` | `bone_mapping_coverage_ratio` | `== 1` | `ratio` | Every required target skeleton bone maps to a declared source joint. |
| `CRIT-MOCAP-02` | `jerk_reduction_ratio` | `>= 0.5` | `ratio` | Filtering reduces peak third-order jerk by at least 50% relative to raw mocap capture. |
| `CRIT-MOCAP-03` | `post_filter_root_drift_m` | `<= 0.02` | `m` | Cumulative post-filter root drift stays at or below 0.02 m. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
