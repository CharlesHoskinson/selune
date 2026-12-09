---
name: web-runtime-capture
description: Capture deterministic browser frames indexed by rational sample clock and verify complete captioned contact-sheet metadata.
---

# Deterministic Web Runtime Capture and Contact Sheet (`web-runtime-capture`)

Confirms that browser frame captures match Blender reference rational sample keys, repeat deterministically, and include complete provenance captions on every contact-sheet panel.

## Trigger and Routing Metadata

- **Primary trigger:** `browser-capture-review`
- **Supporting triggers:** `browser-capture-sheet`, `contact-sheet`
- **Domain:** `capture-review`
- **Pipeline stage:** `review`
- **Route rank:** `50`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Pinned capture metadata (`scene_revision`, `artifact_digest`, `clip_id`, `sample_rate`).
- Browser captured panels (`frame_index`, `rate_num`, `rate_den`, `frame_hash_run1`, `frame_hash_run2`, `caption_fields`).

## Outputs

- Browser capture determinism and contact-sheet audit report (`contact-sheet-capture-report`).
- Non-deterministic or uncaptioned panel frame indices on failure.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-CAP-01` | `rational_frame_parity_match` | `== true` | `bool` | Captured panels match the pinned revision, artifact digest, rational clock, and repeat deterministically. |
| `CRIT-CAP-02` | `contact_sheet_captions_complete` | `== true` | `bool` | Every contact-sheet panel declares frame index, rational timestamp, scene revision, and active backend. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
