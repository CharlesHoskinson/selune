---
name: anim-secondary-physics
description: Measure spring or Verlet secondary motion response for peak overshoot, settling time, and finite energy stability under a pinned step and seed.
---

# Secondary Motion Spring and Verlet Physics (`anim-secondary-physics`)

Audits damped spring and Verlet chains (cloth, hair, gear) against overshoot limits, settling time bounds, and non-explosive energy decay.

## Trigger and Routing Metadata

- **Primary trigger:** `secondary-spring-physics`
- **Supporting triggers:** `cloth-verlet-check`, `overlap-dynamics`
- **Domain:** `secondary-physics`
- **Pipeline stage:** `polish`
- **Route rank:** `50`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Pinned solver config (`step_dt`, `update_order`, `seed`, `target_value`, `step_amplitude`).
- Time-series displacement samples across frames (`samples`).

## Outputs

- Secondary dynamics response report (`secondary-physics-report`).
- Overshoot and unsettled frame indices when damped bounds are exceeded.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-PHYS-01` | `max_overshoot_ratio` | `<= 0.25` | `ratio` | Normalized spring overshoot (peak - target) / amplitude stays at or below 0.25. |
| `CRIT-PHYS-02` | `settling_time_s` | `<= 0.5` | `s` | Time to settle permanently within 2% of target stays at or below 0.50 s. |
| `CRIT-PHYS-03` | `finite_stable_samples` | `== true` | `bool` | All simulated positions remain finite without solver divergence. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
