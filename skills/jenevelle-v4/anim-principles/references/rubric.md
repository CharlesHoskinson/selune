# Animation Principles Audit Technical Rubric

**Skill:** `anim-principles` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Audits the twelve classical principles against quantitative arc geometry and pose silhouette readability metrics.

## Evaluation Formulas

1. Checklist ratio = (count of distinct canonical 12 principles with non-empty review entry) / 12.
2. Arc deviation at frame f = sqrt((x-rx)^2 + (y-ry)^2 + (z-rz)^2) in meters.
3. Silhouette readability = min over key poses of reviewer-verified silhouette separation score in [0, 1].

## Failure Interpretation and Escalation

- When `CRIT-PRIN-01` fails, audit each omitted principle explicitly rather than marking the pass complete.
- When `CRIT-PRIN-02` fails, inspect breakdown frames flagged in `triggering_frames` and restore smooth arc tangents.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
