# Secondary Motion Spring and Verlet Physics Technical Rubric

**Skill:** `anim-secondary-physics` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Validates deterministic secondary spring/Verlet chains with pinned time-step, update order, and random seed.

## Evaluation Formulas

1. Overshoot ratio = max(0, max_f(x[f]) - target_value) / step_amplitude.
2. Settling time = (last frame index where |x[f] - target_value| > 0.02 * step_amplitude) * dt.

## Failure Interpretation and Escalation

- When `CRIT-PHYS-01` or `CRIT-PHYS-02` fails, increase damping ratio or clamp substep impulse.
- When `CRIT-PHYS-03` fails, reduce substep `dt` or clamp Verlet stiffness.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
