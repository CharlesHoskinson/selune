# MoonBit WebGPU Command-Buffer and Benchmark Audit Technical Rubric

**Skill:** `moonbit-webgpu-engine` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Verifies StagingArena/frame-envelope host-boundary invariants and benchmark profiles for the MoonBit 1.0 RC1 WebGPU engine.

## Evaluation Formulas

1. Subtraction-safe span check: offset >= 0, byte_count > 0, offset <= capacity, byte_count <= capacity - offset, offset % alignment === 0, byte_count % alignment === 0.
2. Generation guard: cmd.renderer_generation === active_renderer_generation.

## Failure Interpretation and Escalation

- When `CRIT-ENG-01` fails, reject the entire frame envelope prior to issuing any GPUQueue.writeBuffer call.
- When `CRIT-ENG-02` fails, retire stale GPU resource handles and rebuild pipelines for the active generation.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
