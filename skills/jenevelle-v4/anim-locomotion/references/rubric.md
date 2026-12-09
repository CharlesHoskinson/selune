# Locomotion Gait and Contact Verification Technical Rubric

**Skill:** `anim-locomotion` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Verifies grounded biped or quadruped locomotion cycles using physical units (meters and meters per second) on the rational sample clock.

## Evaluation Formulas

1. Foot slide velocity during consecutive planted frames = hypot(x[f]-x[f-1], z[f]-z[f-1]) / dt.
2. Ground penetration at frame f = max(0, ground_y_m - foot_y[f]).
3. Root lateral drift = max_f |root_x[f] - expected_x|.
4. Loop discontinuity = ||pose_end_extrapolated - pose_start|| in meters.

## Failure Interpretation and Escalation

- When `CRIT-LOCO-01` fails, lock IK foot constraints during stance frames listed in `triggering_frames`.
- When `CRIT-LOCO-04` fails, match tangent slopes and pelvis height across the loop seam.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
