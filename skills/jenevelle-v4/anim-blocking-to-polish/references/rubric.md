# Blocking to Polish Stage Gates Technical Rubric

**Skill:** `anim-blocking-to-polish` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Guards review stage integrity so final polish cannot be approved without verified stepped blocking and spline gates on the current revision.

## Evaluation Formulas

1. Stage index map: Draft=0, BlockingApproved=1, SplineApproved=2, PolishApproved=3.
2. Every forward step satisfies `idx(to_stage) === idx(from_stage) + 1`; reopen steps decrease index and require subsequent sequential re-approval.

## Failure Interpretation and Escalation

- When `CRIT-STAGE-01` fails, record the missing intermediate stage approval before requesting polish sign-off.
- When `CRIT-STAGE-02` fails, re-run and re-approve checkpoints against the updated `scene_revision`.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
