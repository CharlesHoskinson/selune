# Spacing and Curve Derivative Analysis Technical Rubric

**Skill:** `anim-spacing-curves` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Evaluates curve smoothness via discrete derivatives and enforces strict pose-fidelity bounds when reducing dense baked keys.

## Evaluation Formulas

1. Rational step dt = sample_rate.den / sample_rate.num (e.g., 1/24 s).
2. Velocity v[i] = (p[i+1] - p[i]) / dt; acceleration a[i] = (v[i+1] - v[i]) / dt; jerk j[i] = ||(a[i+1] - a[i]) / dt||.
3. Pose reduction error at frame i = 1000 * ||p_dense[i] - p_reduced[i]|| in millimeters.

## Failure Interpretation and Escalation

- When `CRIT-SPACE-01` fails, smooth spline handle kinks at the reported `triggering_frames`.
- When `CRIT-SPACE-02` fails, tighten key reduction tolerance or re-insert keys at the flagged frames.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
