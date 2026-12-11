# Voxel Stylized Stepped Bake Verification Technical Rubric

**Skill:** `voxel-stylized-anim` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Validates stylized voxel animation bakes so stepped timing and discrete grid alignment survive export and playback.

## Evaluation Formulas

1. Hold check: consecutive identical pose run lengths must satisfy run_length % hold_step_frames === 0.
2. Grid snap error for coordinate c = |c - round(c / voxel_unit_m) * voxel_unit_m|.

## Failure Interpretation and Escalation

- When `CRIT-VOX-01` fails, switch curve interpolation to STEPPED on the flagged frames.
- When `CRIT-VOX-02` fails, quantize baked coordinates to integer multiples of `voxel_unit_m`.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
