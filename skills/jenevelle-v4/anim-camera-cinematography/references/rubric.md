# Camera Framing and Cinematography Technical Rubric

**Skill:** `anim-camera-cinematography` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Evaluates deterministic camera projection bounds and motion-line continuity independent of viewport chrome.

## Evaluation Formulas

1. NDC bounds containment requires min_x >= safe.min_x, max_x <= safe.max_x, min_y >= safe.min_y, max_y <= safe.max_y.
2. Headroom ratio = (1.0 - max_y) / 2.0.
3. For `left-to-right`, screen centroid delta dx >= -1e-4 on moving frames; opposite sign for `right-to-left`.

## Failure Interpretation and Escalation

- When `CRIT-CAM-01` or `CRIT-CAM-02` fails, widen focal length or adjust camera track damping on the flagged frames.
- When `CRIT-CAM-03` fails, check for unintended camera cut or 180-degree axis violation.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
