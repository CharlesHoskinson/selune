# Rig Topology and Skin Weight Validation Technical Rubric

**Skill:** `rig-and-skin` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Guards skinned rig compatibility before Blender export and MoonBit GLB runtime admission.

## Evaluation Formulas

1. Topological order check: for every joint i, parent_index === -1 or (0 <= parent_index < i).
2. Weight sum error for vertex v: |sum_k w_{v,k} - 1.0|; joint indices must satisfy 0 <= joint_index < joints.length.

## Failure Interpretation and Escalation

- When `CRIT-RIG-02` fails, prune and renormalize influences to top 4 per vertex before export.
- When `CRIT-RIG-03` fails, renormalize vertex weights so sums equal 1.0 within 1e-3.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
