# Animation Director Technical Rubric

**Skill:** `anim-director` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Audits shot beat continuity over rational frame indices and verifies human ownership of shot criteria approval.

## Evaluation Formulas

1. Timeline coverage ratio = (unique covered frames in [0, N-1] without overlaps) / N; overlaps or missing frames flag exact frame indices.
2. Approval validity requires `actor_id` matching `/^human:[a-z0-9._-]+$/`, matching `scene_revision`, matching `criteria_version`, and `approved === true`.

## Failure Interpretation and Escalation

- When `CRIT-DIR-01` fails, adjust beat start/end frames to eliminate gaps or overlaps before blocking begins.
- When `CRIT-DIR-02` fails, obtain explicit human approval on the active revision; automated sign-off is rejected.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
