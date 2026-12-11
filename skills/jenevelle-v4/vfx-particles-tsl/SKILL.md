---
name: vfx-particles-tsl
description: Check seeded particle and vertex-animation-texture (VAT) deterministic replay and capture GPU shader pass timing against budget.
---

# VFX Particles, VAT Replay, and Shader Timing (`vfx-particles-tsl`)

Verifies bitwise replay parity of seeded particle/VAT simulations, checks p95 shader pass timing in milliseconds, and enforces peak active particle buffer capacity.

## Trigger and Routing Metadata

- **Primary trigger:** `vfx-particles-vat`
- **Supporting triggers:** `shader-timing-check`, `vat-replay`
- **Domain:** `vfx-shaders`
- **Pipeline stage:** `polish`
- **Route rank:** `65`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Seeded replay state digests (`replay_run_a_digest`, `replay_run_b_digest`, `seed`).
- Captured per-frame GPU pass timings (`gpu_pass_times_ms`) and peak active particle counts (`active_particles_per_frame`).

## Outputs

- Particle/VAT determinism and GPU timing report (`vfx-timing-report`).
- Budget overrun frame indices or replay digest divergence diagnostics on failure.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-VFX-01` | `deterministic_replay_match` | `== true` | `bool` | Two seeded replays produce byte-identical particle and VAT state digests. |
| `CRIT-VFX-02` | `p95_gpu_pass_ms` | `<= 4` | `ms` | 95th-percentile GPU shader/VFX pass time stays at or below 4.0 ms. |
| `CRIT-VFX-03` | `peak_active_particles` | `<= 4096` | `count` | Peak active particle count stays within the 4096-particle buffer capacity. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
