---
name: facial-lipsync
description: Compare paired viseme morph keys against phoneme onset timing on the rational clip clock and validate morph weight bounds.
---

# Facial Performance and Lip-Sync Alignment (`facial-lipsync`)

Verifies viseme-to-phoneme temporal alignment within one 24 fps frame (41.67 ms) and ensures every phoneme cue pairs with a valid bounded morph weight.

## Trigger and Routing Metadata

- **Primary trigger:** `facial-lipsync-timing`
- **Supporting triggers:** `viseme-sync`, `morph-target-speech`
- **Domain:** `facial`
- **Pipeline stage:** `polish`
- **Route rank:** `55`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`

## Inputs

- Clip sample clock (`sample_rate = { num, den }`).
- Paired phoneme and viseme cues (`cue_id`, `phoneme`, `viseme`, `phoneme_frame`, `viseme_frame`, `weight`).

## Outputs

- Viseme-phoneme synchronization report (`facial-lipsync-report`).
- Exact out-of-sync frame indices and offset timings in milliseconds on violation.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-FACE-01` | `max_viseme_phoneme_offset_ms` | `<= 41.67` | `ms` | Maximum absolute offset between paired viseme and phoneme onset stays within 1 frame (41.67 ms at 24 fps). |
| `CRIT-FACE-02` | `paired_phoneme_coverage_ratio` | `== 1` | `ratio` | Every phoneme cue pairs with a valid viseme name and finite morph weight in [0, 1]. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
