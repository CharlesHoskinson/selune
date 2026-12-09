---
name: blender-pipeline
description: Verify pinned headless Blender job profile digests, Khronos glTF validation results, and asymmetric rig re-import joint parity.
---

# Headless Blender Job and Re-Import Parity (`blender-pipeline`)

Audits external headless Blender authoring job records (keeping all bpy Python scripts outside MoonBit repositories) and verifies meter-scale axis conversion parity after GLB re-import.

## Trigger and Routing Metadata

- **Primary trigger:** `blender-headless-export`
- **Supporting triggers:** `blender-reimport-parity`, `glb-export-check`
- **Domain:** `blender-export`
- **Pipeline stage:** `export`
- **Route rank:** `45`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Pinned tool profile (`blender_digest`, `script_digest`, `validator_digest`, `exporter_preset`).
- Exported vs re-imported joint positions in meters (`exported_joints_m`, `reimported_joints_m`).
- Khronos glTF validator error count (`khronos_error_count`).

## Outputs

- Headless Blender export and round-trip parity report (`blender-reimport-report`).
- Unpinned digests, axis drift joints, or validator errors on failure.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-BLEN-01` | `profile_digest_pinned` | `== true` | `bool` | Blender binary, bpy script, exporter preset, and validator carry pinned sha256 digests. |
| `CRIT-BLEN-02` | `reimport_joint_pos_error_m` | `<= 0.001` | `m` | Maximum joint position error between exported rig and validated re-import stays at or below 0.001 m. |
| `CRIT-BLEN-03` | `khronos_validation_errors` | `== 0` | `count` | Khronos glTF validator reports zero errors on final exported GLB bytes. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
