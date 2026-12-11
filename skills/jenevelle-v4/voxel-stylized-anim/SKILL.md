---
name: voxel-stylized-anim
description: Verify stepped hold counts and voxel-grid snap quantization rules against the pinned stylized bake profile.
---

# Voxel Stylized Stepped Bake Verification (`voxel-stylized-anim`)

Ensures stylized stepped animations respect hold-on-N cadence and integer voxel-grid coordinate quantization without accidental spline interpolation.

## Trigger and Routing Metadata

- **Primary trigger:** `voxel-stylized-bake`
- **Supporting triggers:** `stepped-holds`, `unranked-stylized-motion`
- **Domain:** `stylized-voxel`
- **Pipeline stage:** `bake`
- **Route rank:** `20`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Stepped bake profile (`hold_step_frames`, `voxel_unit_m`).
- Baked per-frame translations (`frame_positions_m`) over the clip.

## Outputs

- Stylized stepped-bake audit report (`voxel-stepped-bake-report`).
- Frame indices breaking hold cadence or voxel grid quantization on failure.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-VOX-01` | `hold_count_matches_profile` | `== true` | `bool` | Every pose run holds for an exact multiple of the stepped bake profile hold count. |
| `CRIT-VOX-02` | `max_voxel_grid_snap_error_m` | `<= 0.0001` | `m` | Every baked coordinate snaps to an integer multiple of voxel_unit_m within 0.0001 m. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
