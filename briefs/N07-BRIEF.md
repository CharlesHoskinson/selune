# Worker N07 (`worker-07`) Brief — Capture & Motion Review (`SWB4-121..127`)

Load and follow `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/code/selune/skills/spec/SKILL.md`, and `/home/charl/code/jenevelle-threejs/v4-integration/briefs/SHARD-COMMON.md`.

## Exclusive Write Grants
- `/home/charl/code/jenevelle-threejs/v4-integration/libs/jenevelle/v4_review`
- `/home/charl/code/jenevelle-threejs/v4-integration/tools/jenevelle-v4-review`
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/checks/acceptance/motion-review-and-capture`
- Private build cache: `/home/charl/.cache/ai-scratch/v4-build-worker-07`

## Authoritative Inputs (Read Windowed Excerpts)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/specs/motion-review-and-capture/spec.md` (`SWB4-121`..`SWB4-127`)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/design.md` (lines 58-59, 70-79, 93-105)
- Optional shot brief once `N06` lands: `/home/charl/code/jenevelle-threejs/v4-integration/skills/jenevelle-v4/fixtures/shot-brief-01.json` (use compatible canonical schema: `scene_revision: "rev-0001"`, `clip_id: "walk_cycle_01"`, `rate: 24/1`, `frame_count: 24`).

## Deliverables
1. **Pure MoonBit package `libs/jenevelle/v4_review/`** (`moon.pkg`, `pkg.generated.mbti`, passes `moon check` & `moon test` with `--frozen --deny-warn` on `js`, `native`, `wasm-gc`):
   - `SWB4-121` Rational frame capture keys (`RationalTime { num, den }` with `den > 0`, reduced gcd canonical form, exact Blender <-> browser equivalence key `(scene_revision, artifact_digest, clip_id, frame_index, rate_num, rate_den)`, rounding only at renderer boundary). Export pure predicate helpers for `N04` formal binding.
   - `SWB4-122` Deterministic motion metric evaluator: computes velocity, acceleration, jerk, foot contact velocity (foot slide), ground penetration, root drift, and loop/transition discontinuity with units, explicit thresholds, sample interval, and exact triggering frame indices. Include positive clean gait fixture + negative controls (injected foot slide, injected discontinuity, injected penetration) that MUST detect and flag exact frames!
   - `SWB4-123` Stale review input refusal: reject capture pairs or approval attempts whose `scene_revision`, `artifact_digest`, `clip_id`, `sample_clock`, or `criteria_version` mismatches the current active revision.
   - `SWB4-124` Review stage progression state machine: `Draft -> BlockingApproved -> SplineApproved -> PolishApproved` (with explicit rejection/reopen transitions); refuses stage skips (e.g., `Draft -> PolishApproved`) and resets approval on revision bump.
   - `SWB4-125` Readable evidence surface renderer (semantic HTML/SVG contact sheet generator, metric plots, trail overlay SVG, Read-mode 65-75ch semantic tables & captioned figures, 10-value verdict badges).
   - `SWB4-126` Human final approval record: requires explicit human actor ID, revision digest, capture digests, criteria version, intervention count (tracks manual interventions honestly; refuses automated/unapproved final sign-off!).
   - `SWB4-127` Invalid capture sample refusal: reject negative frame index, zero/negative denominator, non-finite coordinates, mismatched joint counts, or out-of-range sample timestamps.
2. **CLI tool `tools/jenevelle-v4-review/`** (Node/ESM `.mjs` invoking compiled `v4_review` JS or driving deterministic SVG/PNG contact sheet & trail overlay generation + optional browser capture invocation hook for `N10` — zero `.py` under `libs/`).
3. **Executable runner `openspec/changes/jenevelle-v4/checks/acceptance/motion-review-and-capture`** (`chmod +x`):
   - Handles `SWB4-121`..`SWB4-127`, runs real positive + negative controls in `v4_review` + `tools/jenevelle-v4-review/`, exits `0` only on real pass.
4. **`libs/jenevelle/v4_review/receipt.json`** (L0 empirical receipt, exact verdicts, SHA-256 digests, exported formal transition/predicate list for `N04`).
