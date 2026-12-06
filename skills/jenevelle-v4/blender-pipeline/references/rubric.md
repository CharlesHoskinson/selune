# Headless Blender Job and Re-Import Parity Technical Rubric

**Skill:** `blender-pipeline` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Bridges the external Blender bpy tool tree (`tools/jenevelle-v4-blender/`) to the MoonBit runtime with zero Python inside `skills/` or `libs/`.

## Evaluation Formulas

1. Profile pin check requires non-empty `sha256:` digests on executable, script, and validator plus explicit axis preset.
2. Joint parity error = max_j ||exported_joints_m[j] - reimported_joints_m[j]|| in meters.

## Failure Interpretation and Escalation

- When `CRIT-BLEN-01` fails, re-pin tool digests in the external Blender job profile before running.
- When `CRIT-BLEN-02` fails, inspect Blender Z-up to glTF Y-up conversion and unit scale.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
