# VFX Particles, VAT Replay, and Shader Timing Technical Rubric

**Skill:** `vfx-particles-tsl` | **Criteria version:** `1.0.0`

## Scope and Measurement Basis

Audits deterministic seeded particle/VAT replay and shader performance budgets across target GPU profiles.

## Evaluation Formulas

1. Replay match: replay_run_a_digest === replay_run_b_digest with non-empty sha256 prefix.
2. p95 GPU pass time: sorted_times[ceil(0.95 * N) - 1] in milliseconds.

## Failure Interpretation and Escalation

- When `CRIT-VFX-01` fails, pin PRNG seed and update order across particle/VAT passes.
- When `CRIT-VFX-02` fails, simplify overdraw or lower emitter rate on flagged frames.

## Human Review Checkpoints

- Technical checks identify quantitative defects on the pinned fixture and record exact triggering frame indices.
- Human reviewers approve `BlockingApproved`, `SplineApproved`, and `PolishApproved` gates for the active `scene_revision`.
- Every authored correction or manual repair is logged as a stage-attributed intervention in the shot review trace.
