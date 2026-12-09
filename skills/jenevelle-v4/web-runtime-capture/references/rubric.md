# Deterministic Web Runtime Capture and Contact Sheet Technical Rubric

**Skill:** `web-runtime-capture` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Guarantees equivalent rational frame selection between Blender and browser renders and legible provenance on every contact sheet.

## Evaluation Formulas

1. Parity match requires panel `scene_revision`, `artifact_digest`, `rate_num`, `rate_den` match shot header and `frame_hash_run1 === frame_hash_run2`.
2. Caption completeness requires non-empty `frame_label`, `rational_time_label`, `revision_label`, and `backend_label`.

## Failure Interpretation and Escalation

- When `CRIT-CAP-01` fails, verify deterministic stepping clock and check for stale GPU artifact digests.
- When `CRIT-CAP-02` fails, populate missing panel provenance metadata before publishing the contact sheet.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
