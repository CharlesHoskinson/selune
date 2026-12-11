# Lighting Value Map and Silhouette Review Technical Rubric

**Skill:** `anim-lighting-lookdev` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Checks figure-ground value separation and keeps renderer-specific shading strictly outside the binary silhouette comparator.

## Evaluation Formulas

1. Luminance contrast ratio = (max(L_sub, L_bg) + 0.05) / (min(L_sub, L_bg) + 0.05).
2. Silhouette IoU = |A intersect B| / |A union B| over flattened binary pixel masks.

## Failure Interpretation and Escalation

- When `CRIT-LOOK-01` fails, increase key/rim separation or darken background value planes.
- When `CRIT-LOOK-02` fails, inspect geometry, camera FOV, or joint-pose parity before adjusting shaders.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
