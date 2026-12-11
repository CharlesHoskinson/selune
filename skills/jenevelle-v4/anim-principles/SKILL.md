---
name: anim-principles
description: Audit the twelve principles of animation against reference poses, arc geometry heuristics, and a structured reviewer checklist.
---

# Animation Principles Audit (`anim-principles`)

Evaluates twelve-principle checklist completeness, limb arc deviation against reference splines, and silhouette readability scores on key poses.

## Trigger and Routing Metadata

- **Primary trigger:** `principles-pose-audit`
- **Supporting triggers:** `pose-quality`, `unranked-stylized-motion`
- **Domain:** `craft-principles`
- **Pipeline stage:** `review`
- **Route rank:** `20`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Twelve-principle checklist records (`principle`, `status`, `evidence_note`).
- Sampled limb trajectory points paired with reference arc positions (`[x, y, z]` in meters).
- Key-pose silhouette readability scores (`0.0` to `1.0`).

## Outputs

- Twelve-principles heuristic audit report (`principles-review-checklist`).
- Missing principles and arc-deviation triggering frames when violated.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-PRIN-01` | `twelve_principles_checklist_ratio` | `== 1` | `ratio` | All twelve animation principles carry explicit measured or reviewer checklist entries. |
| `CRIT-PRIN-02` | `arc_deviation_max_m` | `<= 0.03` | `m` | Maximum Euclidean deviation of limb path from the reference arc remains at or below 0.03 m. |
| `CRIT-PRIN-03` | `silhouette_readability_score` | `>= 0.85` | `ratio` | Minimum key-pose silhouette readability score meets or exceeds 0.85. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
