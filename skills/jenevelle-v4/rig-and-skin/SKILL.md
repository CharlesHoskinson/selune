---
name: rig-and-skin
description: Validate joint naming conventions, topological parent order, rest pose fidelity, normalized skin weight sums, and core 4-influence limits.
---

# Rig Topology and Skin Weight Validation (`rig-and-skin`)

Enforces GLB 2.0 core skinning constraints: valid unique ASCII joint names, acyclic topological parent indices, at most 4 joint influences per vertex, normalized finite weights, and rest-pose deformation accuracy.

## Trigger and Routing Metadata

- **Primary trigger:** `rig-skin-validation`
- **Supporting triggers:** `auto-rigging`, `skin-weights-check`
- **Domain:** `rigging`
- **Pipeline stage:** `asset-prep`
- **Route rank:** `12`
- **Requirement coverage:** `SWB4-101`, `SWB4-102`, `SWB4-103`, `SWB4-104`

## Inputs

- Joint hierarchy (`joints`: `name`, `parent_index`).
- Per-vertex skin weights (`vertex_weights`: arrays of `{ joint_index, weight }`).
- Rest-pose and test-deformation vertex delta checks (`rest_pose_deltas_m`).

## Outputs

- Rig and skinning integrity report (`rig-skin-validation-report`).
- Offending joint or vertex indices when naming, topology, weight sum, or influence cap fails.

## Technique Checks and Threshold Criteria

All checks evaluate against rational sample clock `sample_rate = { num, den }` (rounding only at renderer boundaries) and emit exact 10-value verdicts (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

| Criterion ID | Metric | Threshold | Unit | Description |
| --- | --- | --- | --- | --- |
| `CRIT-RIG-01` | `joint_naming_and_topology_valid` | `== true` | `bool` | Joint names are unique ASCII identifiers and parent indices form a topological DAG. |
| `CRIT-RIG-02` | `max_vertex_influences` | `<= 4` | `count` | Every skinned vertex uses at most 4 joint influences (GLB 2.0 core profile). |
| `CRIT-RIG-03` | `max_weight_sum_error` | `<= 0.001` | `ratio` | Maximum |sum(weights) - 1.0| across all vertices stays at or below 0.001 with finite non-negative weights. |
| `CRIT-RIG-04` | `rest_pose_deformation_error_m` | `<= 0.002` | `m` | Rest-pose skinning delta against bind mesh stays at or below 0.002 m. |

## On-Demand Local References

- [references/criteria.json](references/criteria.json) — machine-readable criterion thresholds, units, sample interval, and routing metadata.
- [references/rubric.md](references/rubric.md) — technical measurement formulas, review procedure, and human approval checkpoints.
- [scripts/check.mjs](scripts/check.mjs) — standalone portable Node ESM technique check runner (zero Python dependencies).
- [assets/fixture.json](assets/fixture.json) — pinned positive acceptance fixture and negative control mutant for `scene_revision = "rev-0001"`.
