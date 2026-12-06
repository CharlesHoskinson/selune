# Mocap Cleanup and Retarget Verification Technical Rubric

**Skill:** `mocap-cleanup-retarget` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Audits retargeting fidelity and low-pass cleanup on normalized interchange motion clips.

## Evaluation Formulas

1. Peak jerk = max_i ||(p[i+3] - 3p[i+2] + 3p[i+1] - p[i]) / dt^3||.
2. Jerk reduction ratio = (peak_jerk_raw - peak_jerk_filtered) / peak_jerk_raw.
3. Root drift = ||root_end_actual_m - root_end_expected_m|| in meters.

## Failure Interpretation and Escalation

- When `CRIT-MOCAP-01` fails, supply explicit source bindings for every unmapped target bone.
- When `CRIT-MOCAP-02` fails, adjust Butterworth cutoff frequency and re-verify foot contact after filtering.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
