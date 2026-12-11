---
name: anim-blocking-to-polish
description: Record stepped blocking, spline, and final polish checkpoints and validate strict ordered stage progression and gate evidence.
---

# Blocking to Polish Stage Gates (`anim-blocking-to-polish`)

Enforces sequential animation review progression from Draft through BlockingApproved, SplineApproved, and PolishApproved without skipping stages or reusing stale revisions.

## Trigger and Routing Metadata

- **Primary trigger:** `stage-gate-progression`
- **Supporting triggers:** `blocking-to-polish-gates`, `checkpoint-audit`
- **Domain:** `workflow-gates`
- **Pipeline stage:** `polish`
- **Route rank:** `40`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`, `SWB4-105`

## Inputs

- Active `scene_revision` and `criteria_version`.
- Ordered checkpoint transition log (`from_stage`, `to_stage`, `actor_id`, `scene_revision`, `evidence_ref`).

## Outputs

- Stage-gate progression audit report (`stage-gate-checkpoint-report`).
- Illegal jump or stale revision diagnostics on failure.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-STAGE-01` | `ordered_stage_gates_complete` | `== true` | `bool` | Transitions advance strictly one stage at a time from Draft through BlockingApproved, SplineApproved, and PolishApproved. |
| `CRIT-STAGE-02` | `checkpoint_revision_match` | `== true` | `bool` | Every approval checkpoint matches the active scene revision and carries non-empty gate evidence and human actor ID. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
