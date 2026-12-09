---
name: moonbit-webgpu-engine
description: Exercise frame-envelope buffer-span layout, renderer generation guards, and benchmark frame-time profiles against the engine fixture.
---

# MoonBit WebGPU Command-Buffer and Benchmark Audit (`moonbit-webgpu-engine`)

Validates overflow-safe subtraction bounds and byte alignment for staged WebGPU buffer spans, rejects stale renderer generation handles, and audits p95 benchmark frame times.

## Trigger and Routing Metadata

- **Primary trigger:** `moonbit-engine-bench`
- **Supporting triggers:** `command-buffer-layout`, `webgpu-benchmark`
- **Domain:** `engine-runtime`
- **Pipeline stage:** `benchmark`
- **Route rank:** `70`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Frame envelope (`active_renderer_generation`, `arena_capacity_bytes`, `buffer_spans`, `draw_commands`).
- Benchmark frame timings (`frame_times_ms`) against 60 Hz budget (`16.67 ms`).

## Outputs

- Command-buffer layout and benchmark profile report (`engine-command-buffer-report`).
- Out-of-bounds span indices, stale handle IDs, or budget overrun frames on failure.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-ENG-01` | `buffer_span_bounds_valid` | `== true` | `bool` | Every buffer span satisfies alignment and overflow-safe subtraction bounds (byte_count <= capacity - offset). |
| `CRIT-ENG-02` | `renderer_generation_current` | `== true` | `bool` | Every draw command handle belongs strictly to the active renderer generation. |
| `CRIT-ENG-03` | `frame_budget_p95_ms` | `<= 16.67` | `ms` | 95th-percentile benchmark frame time stays within the 16.67 ms (60 Hz) budget. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
